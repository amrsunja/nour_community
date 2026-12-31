import 'dart:io';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart' show AppleLogoPainter;

/// Stacked "Sign in with Apple" (iOS only) and "Sign in with Google" buttons.
/// Apple comes first: its guidelines ask for at least equal prominence.
class SocialAuthButtons extends ConsumerWidget {
  const SocialAuthButtons({
    super.key,
    required this.onApple,
    required this.onGoogle,
    this.enabled = true,
  });

  final VoidCallback onApple;
  final VoidCallback onGoogle;
  final bool enabled;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (Platform.isIOS)
          SocialAuthButton.apple(
            label: l10n.auth_sign_in_with_apple,
            enabled: enabled,
            onTap: onApple,
          ),
        SocialAuthButton.google(
          label: l10n.auth_sign_in_with_google,
          enabled: enabled,
          onTap: onGoogle,
        ),
      ],
    );
  }
}

enum _SocialAuthProvider { apple, google }

/// Full-width provider button following the providers' branding rules:
/// - Apple: white style (required on dark backgrounds), black logo and title,
///   https://developer.apple.com/design/human-interface-guidelines/sign-in-with-apple
/// - Google: dark theme with the standard multicolour logo,
///   https://developers.google.com/identity/branding-guidelines
///
/// The colors are the providers' own, hence not design-system tokens.
class SocialAuthButton extends StatelessWidget {
  const SocialAuthButton.apple({
    super.key,
    required this.label,
    this.onTap,
    this.enabled = true,
  }) : _provider = _SocialAuthProvider.apple;

  const SocialAuthButton.google({
    super.key,
    required this.label,
    this.onTap,
    this.enabled = true,
  }) : _provider = _SocialAuthProvider.google;

  final _SocialAuthProvider _provider;
  final String label;
  final VoidCallback? onTap;
  final bool enabled;

  static const double _height = 48;

  /// Apple: the title is 43% of the button height, in the system font.
  static const double _fontSize = _height * 0.43;

  @override
  Widget build(BuildContext context) {
    final isApple = _provider == _SocialAuthProvider.apple;

    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: enabled ? 1 : 0.5,
        child: UITap(
          onTap: enabled ? onTap : null,
          child: Container(
            height: _height,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: isApple ? Colors.white : const Color(0xFF131314),
              borderRadius: BorderRadius.circular(4),
              border: isApple ? null : Border.all(color: const Color(0xFF8E918F)),
            ),
            // Long translations shrink instead of being cut.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: isApple ? 8 : 10,
                children: [
                  if (isApple)
                    const Padding(
                      // Optically centers the logo on the title.
                      padding: EdgeInsets.only(bottom: 3),
                      child: CustomPaint(
                        size: Size(_fontSize * 25 / 31, _fontSize),
                        painter: AppleLogoPainter(color: Colors.black),
                      ),
                    )
                  else
                    Assets.images.google.image(width: 20, height: 20),
                  Text(
                    label,
                    maxLines: 1,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      inherit: false,
                      // System font: San Francisco on iOS, Roboto on Android.
                      fontFamily: Platform.isIOS ? '.SF Pro Text' : 'Roboto',
                      fontSize: _fontSize,
                      fontWeight: FontWeight.w500,
                      letterSpacing: -0.41,
                      color: isApple ? Colors.black : const Color(0xFFE3E3E3),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
