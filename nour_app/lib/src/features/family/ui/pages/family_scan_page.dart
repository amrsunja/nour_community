import 'package:app_settings/app_settings.dart';
import 'package:auto_route/auto_route.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:nour/src/core/design_system/design_system.dart';
import 'package:nour/src/core/locale/l10n.dart';

import '../../domain/family_code.dart';

/// In-app QR scanner (05 §6.2). Accepts an invite URL or a raw code; any
/// other QR is ignored (untrusted input, R4.6). Pops with the normalized code.
/// The camera permission is requested only here, when the user chose to scan.
@RoutePage()
class FamilyScanPage extends HookConsumerWidget {
  const FamilyScanPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    final controller = useMemoized(() => MobileScannerController(formats: const [BarcodeFormat.qrCode]));
    final done = useRef(false);
    final invalid = useState(false);

    useEffect(() => controller.dispose, const []);

    void onDetect(BarcodeCapture capture) {
      if (done.value) return;
      for (final b in capture.barcodes) {
        final raw = b.rawValue;
        if (raw == null) continue;
        final code = FamilyCode.fromScan(raw);
        if (code != null) {
          done.value = true;
          HapticFeedback.mediumImpact();
          context.router.maybePop(code);
          return;
        }
      }
      invalid.value = true;
    }

    return Scaffold(
      backgroundColor: UIColorsToken.black,
      body: Stack(
        children: [
          Positioned.fill(
            child: MobileScanner(
              controller: controller,
              onDetect: onDetect,
              errorBuilder: (context, error) => _ScannerError(
                denied: error.errorCode == MobileScannerErrorCode.permissionDenied,
              ),
            ),
          ),
          // Viewfinder
          Center(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: UIColorsToken.textYellow, width: 2),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                UIAppBar(title: l10n.family_scan_title, onBack: () => context.router.maybePop()),
                const Spacer(),
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    invalid.value ? l10n.family_scan_invalid : l10n.family_scan_hint,
                    textAlign: TextAlign.center,
                    style: typo.inter.body.copyWith(color: invalid.value ? UIColorsToken.textYellow : UIColorsToken.white),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ScannerError extends ConsumerWidget {
  const _ScannerError({required this.denied});
  final bool denied;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = ref.watch(l10nProvider);
    final typo = UITheme.of(context).typo;
    return ColoredBox(
      color: UIColorsToken.bgPrimary,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.no_photography_outlined, color: UIColorsToken.textYellow, size: 40),
              const UISpace.vert(16),
              Text(
                denied ? l10n.family_scan_permission_denied : l10n.family_scan_unavailable,
                textAlign: TextAlign.center,
                style: typo.inter.body.copyWith(color: UIColorsToken.white),
              ),
              if (denied) ...[
                const UISpace.vert(16),
                UIButton.secondary(
                  label: l10n.family_scan_open_settings,
                  onTap: () => AppSettings.openAppSettings(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
