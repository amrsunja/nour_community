import 'package:equatable/equatable.dart';

/// Paywall wording read from the RevenueCat offering metadata (`copy` key),
/// so labels can change (or be A/B tested with RevenueCat Experiments)
/// without an app release. Schema: docs/v2_premium/09 §C6.
///
/// Rules:
/// - Display only. Prices are NEVER read from metadata: templates can only
///   reference store values through placeholders (`{price}`, `{percent}`…).
/// - Every text is optional. A missing key, a missing language or an
///   unresolved placeholder falls back to the app's ARB string, so the
///   paywall never shows a blank or a wrong-language label.
class PaywallCopyModel extends Equatable {
  const PaywallCopyModel({
    this.screens = const {},
    this.selectPlan,
    this.selectPlanTrial,
    this.cta,
    this.ctaTrial,
    this.trialLine,
    this.packages = const {},
  });

  static const empty = PaywallCopyModel();

  /// Header + benefits per paywall screen, keyed by `PaywallContext.value`
  /// for contextual paywalls (`dua_wall`, `reciter`, `family`, `widget`) or
  /// `default` for every other context.
  final Map<String, PaywallScreenCopy> screens;

  final LocalizedText? selectPlan;
  final LocalizedText? selectPlanTrial;

  /// Submit button. `cta_trial` may use `{days}`.
  final LocalizedText? cta;
  final LocalizedText? ctaTrial;

  /// Line under the plans when a trial applies: `{days}`, `{price}`.
  final LocalizedText? trialLine;

  /// Per package, keyed by RevenueCat package identifier
  /// (`$rc_annual`, `$rc_monthly`, `family_annual`).
  final Map<String, PaywallPackageCopy> packages;

  /// Never throws: anything malformed is ignored (ARB fallback).
  factory PaywallCopyModel.fromMetadata(Object? raw) {
    final m = _map(raw);
    if (m == null) return empty;
    final screens = _map(m['screens']);
    final packages = _map(m['packages']);
    return PaywallCopyModel(
      screens: {
        if (screens != null)
          for (final e in screens.entries)
            if (_map(e.value) case final s?) e.key: PaywallScreenCopy._fromMap(s),
      },
      selectPlan: LocalizedText.parse(m['select_plan']),
      selectPlanTrial: LocalizedText.parse(m['select_plan_trial']),
      cta: LocalizedText.parse(m['cta']),
      ctaTrial: LocalizedText.parse(m['cta_trial']),
      trialLine: LocalizedText.parse(m['trial_line']),
      packages: {
        if (packages != null)
          for (final e in packages.entries)
            if (_map(e.value) case final p?) e.key: PaywallPackageCopy._fromMap(p),
      },
    );
  }

  @override
  List<Object?> get props => [screens, selectPlan, selectPlanTrial, cta, ctaTrial, trialLine, packages];
}

class PaywallScreenCopy extends Equatable {
  const PaywallScreenCopy({this.title, this.subtitle, this.benefits = const []});

  final LocalizedText? title;
  final LocalizedText? subtitle;
  final List<PaywallBenefitCopy> benefits;

  factory PaywallScreenCopy._fromMap(Map<String, Object?> m) {
    final list = m['benefits'];
    return PaywallScreenCopy(
      title: LocalizedText.parse(m['title']),
      subtitle: LocalizedText.parse(m['subtitle']),
      benefits: [
        if (list is List)
          for (final item in list)
            if (_map(item) case final b?)
              if ((LocalizedText.parse(b['title']), LocalizedText.parse(b['subtitle'])) case (final t?, final s?))
                PaywallBenefitCopy(title: t, subtitle: s),
      ],
    );
  }

  /// The benefit rows in [locale], or null (→ ARB list) when the list is
  /// empty or ANY row lacks this language: never mix languages in one card.
  List<({String title, String subtitle})>? benefitsIn(String locale) {
    if (benefits.isEmpty) return null;
    final rows = <({String title, String subtitle})>[];
    for (final b in benefits) {
      final t = b.title.resolve(locale);
      final s = b.subtitle.resolve(locale);
      if (t == null || s == null) return null;
      rows.add((title: t, subtitle: s));
    }
    return rows;
  }

  @override
  List<Object?> get props => [title, subtitle, benefits];
}

class PaywallBenefitCopy extends Equatable {
  const PaywallBenefitCopy({required this.title, required this.subtitle});
  final LocalizedText title;
  final LocalizedText subtitle;

  @override
  List<Object?> get props => [title, subtitle];
}

class PaywallPackageCopy extends Equatable {
  const PaywallPackageCopy({this.name, this.badge, this.note, this.chip, this.members});

  /// Plan name ("Yearly").
  final LocalizedText? name;

  /// Chip above the card ("Save {percent}%").
  final LocalizedText? badge;

  /// Line under the plan ("Just {price_per_month}/month, billed yearly").
  final LocalizedText? note;

  /// Chip next to the name ("{count} members").
  final LocalizedText? chip;

  /// Value of `{count}` in [chip]. Display only: the server enforces the
  /// real family size.
  final int? members;

  factory PaywallPackageCopy._fromMap(Map<String, Object?> m) {
    final members = m['members'];
    return PaywallPackageCopy(
      name: LocalizedText.parse(m['name']),
      badge: LocalizedText.parse(m['badge']),
      note: LocalizedText.parse(m['note']),
      chip: LocalizedText.parse(m['chip']),
      members: members is num && members > 0 ? members.toInt() : null,
    );
  }

  @override
  List<Object?> get props => [name, badge, note, chip, members];
}

/// `{ "en": "Yearly", "fr": "Annuel", … }`.
class LocalizedText extends Equatable {
  const LocalizedText(this.values);

  final Map<String, String> values;

  static LocalizedText? parse(Object? raw) {
    final m = _map(raw);
    if (m == null) return null;
    final values = <String, String>{
      for (final e in m.entries)
        if (e.value case final String v when v.trim().isNotEmpty) _normalize(e.key): v,
    };
    return values.isEmpty ? null : LocalizedText(values);
  }

  /// Exact locale (`pt_BR`), then its language (`pt`). No cross-language
  /// fallback: the ARB string is better than English for an Arabic reader.
  String? resolve(String locale) {
    final key = _normalize(locale);
    return values[key] ?? values[key.split('_').first];
  }

  /// [resolve] then fill `{placeholders}` from [args]. Null when the text is
  /// missing or a placeholder has no value (→ ARB fallback).
  String? format(String locale, [Map<String, String?> args = const {}]) {
    final template = resolve(locale);
    if (template == null) return null;
    var missing = false;
    final out = template.replaceAllMapped(_placeholder, (match) {
      final value = args[match.group(1)];
      if (value == null) missing = true;
      return value ?? '';
    });
    return missing ? null : out;
  }

  static final _placeholder = RegExp(r'\{([a-z_]+)\}');

  static String _normalize(String locale) => locale.replaceAll('-', '_');

  @override
  List<Object?> get props => [values];
}

/// RevenueCat metadata arrives as `Map<Object?, Object?>` through the
/// platform channel: normalise keys to strings.
Map<String, Object?>? _map(Object? raw) {
  if (raw is! Map) return null;
  return {for (final e in raw.entries) if (e.key != null) e.key.toString(): e.value};
}
