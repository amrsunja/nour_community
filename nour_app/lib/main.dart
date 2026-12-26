import 'dart:async';
import 'dart:ui';

import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart' show LicenseEntryWithLineBreaks, LicenseRegistry;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_stripe/flutter_stripe.dart' as stripe;
import 'package:just_audio_background/just_audio_background.dart';
import 'package:nour/src/core/audio/app_audio_session.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:nour/config/app_runner.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/premium/data/datasources/revenuecat_datasource.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config/app_config.dart';
import 'config/app_flavors.dart';
import 'src/core/utils/constants/constants.dart';
import 'src/core/utils/env_services.dart';
import 'src/core/utils/screen_rotation.dart';

void main() {
	runZonedGuarded<Future<void>>(
		() async {
			WidgetsFlutterBinding.ensureInitialized();

			// Bundled Amiri Quran font (ayah text) is SIL OFL licensed: show its
			// licence on the app's licences page.
			LicenseRegistry.addLicense(() async* {
				final license = await rootBundle.loadString('assets/licenses/AmiriQuran-OFL.txt');
				yield LicenseEntryWithLineBreaks(['Amiri Quran font'], license);
			});

			// init env
			await dotenv.load();

      PackageInfo packageInfo = await PackageInfo.fromPlatform();

			// App configuration
			AppConfig.create(
				appName: kAppName,
				baseUrl: EnvServices.prodBaseUrl,
				flavor: AppFlavors.prod,
				//httpLogs: true,
				httpRequestReries: 5,
        appVersion: packageInfo.version,
        appBuildNumber: packageInfo.buildNumber,
			);

      await Supabase.initialize(
        url: EnvServices.supabaseUrl,
        anonKey: EnvServices.supabaseKey
      );

      // Stripe client SDK (PaymentSheet for zakat & donations). Publishable
      // key only; the secret key lives in Supabase Edge Function secrets.
      // Guarded so a missing/placeholder key never crashes startup — payments
      // simply stay disabled until STRIPE_PUBLISHABLE_KEY is provided.
      final stripeKey = EnvServices.stripePublishableKey;
      if (stripeKey.startsWith('pk_')) {
        stripe.Stripe.publishableKey = stripeKey;
        // Apple Pay merchant id (Xcode "Apple Pay" capability + Stripe dashboard).
        stripe.Stripe.merchantIdentifier = kStripeMerchantIdentifier;
        // Return URL scheme for redirect-based methods (PayPal, 3DS). Declared
        // in ios/Runner/Info.plist and AndroidManifest.xml.
        stripe.Stripe.urlScheme = kStripeUrlScheme;
        await stripe.Stripe.instance.applySettings();
      }

      // Background audio (notification controls + lock-screen).
      await JustAudioBackground.init(
        androidNotificationChannelId: 'com.nour.community.audio',
        androidNotificationChannelName: 'Nour Audio Playback',
        androidNotificationOngoing: true,
        // Monochrome Nour logo (res/drawable/ic_stat_nour.xml) + brand green:
        // the default launcher icon renders as a white square.
        androidNotificationIcon: 'drawable/ic_stat_nour',
        notificationColor: const Color(0xff2C3427),
        preloadArtwork: true,
      );
      // Audio session owner (idle = ambient/mix, playback while reciting).
      await AppAudioSession.instance.init();

			// Init Firebase
  		await Firebase.initializeApp();

      // Analytics: collection on in prod; in app stores it respects the
      // platform consent prompt. Screen views are auto-tracked by the
      // AnalyticsRouteObserver (see app.dart); custom events go through
      // analyticsRepoProvider.
      await FirebaseAnalytics.instance
          .setAnalyticsCollectionEnabled(AppConfig.shared.isProd);

      // Crashlytics: only collect in prod (avoids noise from debug builds).
      await FirebaseCrashlytics.instance
          .setCrashlyticsCollectionEnabled(AppConfig.shared.isProd);

      // Route Flutter framework errors to Crashlytics.
      FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

      // Route uncaught async/platform errors to Crashlytics.
      PlatformDispatcher.instance.onError = (error, stack) {
        FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
        return true;
      };

			// RevenueCat: log level only. It is configured later, once the
			// Supabase session exists (appUserID = auth.uid(), docs/v2_premium/03 §7.3).
			await RevenueCatDatasource.setupLogging();

			// Lock screen rotation
			ScreenRotation.toPortrait();

  		AppRunner.runApplication();

		}, (error, stack) async {
      talker.error(error.toString(), error, stack);
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
		}
	);
}

