import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// One tappable link inside a [LegalConsentCheckbox] text.
class LegalConsentLink {
  const LegalConsentLink({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;
}

/// Required consent checkbox with inline links (terms, privacy…).
///
/// [text] is a localized sentence holding `{{key}}` markers, one per entry
/// of [links]: the markers are replaced by underlined, tappable labels, in
/// whatever order the language puts them (RTL included). Tapping anywhere
/// else on the row toggles the box. [showError] turns the box and text red,
/// for a primary action tapped before the box was ticked.
class LegalConsentCheckbox extends StatefulWidget {
  const LegalConsentCheckbox({
    super.key,
    required this.value,
    required this.onChanged,
    required this.text,
    this.links = const {},
    this.showError = false,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String text;
  final Map<String, LegalConsentLink> links;
  final bool showError;

  /// Marker to pass as an ARB placeholder value, e.g.
  /// `l10n.legal_consent_terms(LegalConsentCheckbox.marker('terms'), …)`.
  static String marker(String key) => '{{$key}}';

  @override
  State<LegalConsentCheckbox> createState() => _LegalConsentCheckboxState();
}

class _LegalConsentCheckboxState extends State<LegalConsentCheckbox> {
  static final _markerRe = RegExp(r'\{\{(\w+)\}\}');
  final List<TapGestureRecognizer> _recognizers = [];

  void _disposeRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _disposeRecognizers();
    super.dispose();
  }

  List<InlineSpan> _spans(TextStyle base, TextStyle linkStyle) {
    _disposeRecognizers();
    final spans = <InlineSpan>[];
    var cursor = 0;
    for (final m in _markerRe.allMatches(widget.text)) {
      if (m.start > cursor) spans.add(TextSpan(text: widget.text.substring(cursor, m.start)));
      final link = widget.links[m.group(1)];
      if (link == null) {
        spans.add(TextSpan(text: m.group(0)));
      } else {
        final r = TapGestureRecognizer()..onTap = link.onTap;
        _recognizers.add(r);
        spans.add(TextSpan(text: link.label, style: linkStyle, recognizer: r));
      }
      cursor = m.end;
    }
    if (cursor < widget.text.length) spans.add(TextSpan(text: widget.text.substring(cursor)));
    return spans;
  }

  @override
  Widget build(BuildContext context) {
    final theme = UITheme.of(context);
    final error = widget.showError && !widget.value;
    final base = theme.typo.inter.caption.copyWith(
      color: error ? UIColorsToken.red : UIColorsToken.textParagraph,
    );
    final linkStyle = base.copyWith(
      color: UIColorsToken.textYellow,
      decoration: TextDecoration.underline,
      decorationColor: UIColorsToken.textYellow,
    );
    final boxColor = widget.value
        ? UIColorsToken.textYellow
        : (error ? UIColorsToken.red : UIColorsToken.textParagraph);

    return Semantics(
      checked: widget.value,
      container: true,
      child: UITap(
        onTap: () {
          HapticFeedback.selectionClick();
          widget.onChanged(!widget.value);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 150),
                child: Icon(
                  widget.value ? Icons.check_box : Icons.check_box_outline_blank,
                  key: ValueKey(widget.value),
                  color: boxColor,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text.rich(TextSpan(style: base, children: _spans(base, linkStyle))),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
