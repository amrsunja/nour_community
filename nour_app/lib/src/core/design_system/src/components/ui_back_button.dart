import 'package:flutter/material.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Back (or close) button with a comfortable tap area.
///
/// The icon is 24 px, too small to hit reliably on its own: [padding] is part
/// of the tap area. Keep the total at 48 x 48 or more, and place the button
/// flush with the screen edge so the edge itself is tappable too.
///
/// Flutter ignores touches outside a parent's bounds, so the button needs real
/// space in the layout. When the header is too short for it, use
/// [UIBackButtonOverlay].
class UIBackButton extends StatelessWidget {
  const UIBackButton({
    super.key,
    required this.onTap,
    this.icon,
    this.color = UIColorsToken.yellow,
    this.semanticLabel,
    this.padding = const EdgeInsetsDirectional.fromSTEB(12, 16, 20, 16),
  });

  final VoidCallback? onTap;

  /// Defaults to the back chevron.
  final String? icon;
  final Color color;

  /// Defaults to the platform's localized "Back".
  final String? semanticLabel;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: semanticLabel ?? MaterialLocalizations.of(context).backButtonTooltip,
      child: UITap(
        onTap: onTap,
        child: Padding(
          padding: padding,
          child: UIIcon(icon ?? UIIconsToken.icons.chevronLeft, color: color),
        ),
      ),
    );
  }
}

/// Floats a [UIBackButton] over the top start corner of [child], for full-screen
/// pages whose header is shorter than the tap area. [child] keeps its own layout and
/// must leave the icon's place empty.
class UIBackButtonOverlay extends StatelessWidget {
  const UIBackButtonOverlay({
    super.key,
    required this.child,
    required this.onBack,
    required this.start,
    required this.top,
  });

  final Widget child;
  final VoidCallback? onBack;

  /// Position of the 24 px icon from the start and top edges of [child].
  final double start;
  final double top;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        PositionedDirectional(
          start: 0,
          top: 0,
          child: UIBackButton(
            onTap: onBack,
            padding: EdgeInsetsDirectional.fromSTEB(start, top, 20, 16),
          ),
        ),
      ],
    );
  }
}
