/// Raw inputs of the Zakat calculator screen.
///
/// Every field is a **monetary value in the user's selected currency** — the
/// user estimates what each asset is worth (e.g. the resale value of their
/// gold, silver and other valuables) rather than entering weights. All assets
/// are pooled following the Hanafi *Dam' al-Amwal* principle, immediate debts
/// are deducted, and the net is measured against the Nisab.
class ZakatInput {
  // ── Zakatable assets (estimated market value) ─────────────────────────────
  final double gold; // estimated value of gold owned
  final double silver; // estimated value of silver owned
  final double other; // other valuables (gemstones, trade goods, …)
  final double cash; // cash & bank balance
  final double savings; // saved for future use
  final double investments; // stocks, ETFs, crypto (ʿurud al-tijarah)
  final double loansGiven; // good receivables (dayn marjuww — expected back)

  // ── Deductible liabilities (immediate debts — dayn al-hal) ────────────────
  final double personalDebts; // personal loans, credit due now
  final double billsDue; // bills & rent due now

  const ZakatInput({
    this.gold = 0,
    this.silver = 0,
    this.other = 0,
    this.cash = 0,
    this.savings = 0,
    this.investments = 0,
    this.loansGiven = 0,
    this.personalDebts = 0,
    this.billsDue = 0,
  });

  double get totalAssets =>
      gold + silver + other + cash + savings + investments + loansGiven;

  double get totalDebts => personalDebts + billsDue;

  /// Net zakatable wealth — the figure measured against the Nisab.
  double get netAssets => totalAssets - totalDebts;
}

/// Outcome of a Zakat calculation (engine result + aggregated totals).
class ZakatResult {
  final double totalAssets;
  final double totalDebts;
  final double netAssets;

  /// Resolved Nisab threshold the [netAssets] are measured against.
  final double nisabThreshold;

  final bool isAboveNisab;

  /// Zakat owed (`netAssets * rate`) when above Nisab, else 0.
  final double zakatDue;

  /// Applied rate (0.025 = 2.5%).
  final double rate;

  /// `true` when [nisabThreshold] comes from fresh market prices, `false`
  /// for the last known (offline) prices or no Nisab at all.
  final bool fromApi;

  const ZakatResult({
    required this.totalAssets,
    required this.totalDebts,
    required this.netAssets,
    required this.nisabThreshold,
    required this.isAboveNisab,
    required this.zakatDue,
    required this.rate,
    this.fromApi = false,
  });

  static const empty = ZakatResult(
    totalAssets: 0,
    totalDebts: 0,
    netAssets: 0,
    nisabThreshold: 0,
    isAboveNisab: false,
    zakatDue: 0,
    rate: ZakatTool.zakatRate,
  );

  ZakatResult copyWith({
    double? totalAssets,
    double? totalDebts,
    double? netAssets,
    double? nisabThreshold,
    bool? isAboveNisab,
    double? zakatDue,
    double? rate,
    bool? fromApi,
  }) {
    return ZakatResult(
      totalAssets: totalAssets ?? this.totalAssets,
      totalDebts: totalDebts ?? this.totalDebts,
      netAssets: netAssets ?? this.netAssets,
      nisabThreshold: nisabThreshold ?? this.nisabThreshold,
      isAboveNisab: isAboveNisab ?? this.isAboveNisab,
      zakatDue: zakatDue ?? this.zakatDue,
      rate: rate ?? this.rate,
      fromApi: fromApi ?? this.fromApi,
    );
  }
}

/// Zakat al-Mal calculation.
///
/// The Nisab (595 g of silver at the live spot price, in the user's currency)
/// comes from the `zakat-nisab` edge function; the 2.5% rate and the Nisab
/// comparison are applied here. When no Nisab is known at all (first use while
/// offline) the result keeps `nisabThreshold = 0` and shows the 2.5% of the net
/// as an estimate, without claiming the Nisab is or isn't reached.
class ZakatTool {
  const ZakatTool._();

  /// Zakat rate on monetary wealth: 2.5% (rubʿ al-ʿushr — 1/40). Hadith of Ali
  /// (ra), Sunan Abu Dawud 1573.
  static const double zakatRate = 0.025;

  /// Pools [input] and measures the net against [nisab] (same currency).
  /// [live] = the Nisab comes from fresh market prices.
  static ZakatResult calculate(ZakatInput input, {double? nisab, bool live = false}) {
    final net = input.netAssets;
    final known = nisab != null && nisab > 0;
    final above = known && net >= nisab;
    return ZakatResult(
      totalAssets: input.totalAssets,
      totalDebts: input.totalDebts,
      netAssets: net,
      nisabThreshold: known ? nisab : 0,
      isAboveNisab: above,
      zakatDue: net <= 0
          ? 0
          : known
          ? (above ? net * zakatRate : 0)
          : net * zakatRate,
      rate: zakatRate,
      fromApi: known && live,
    );
  }
}
