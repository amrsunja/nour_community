import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/enums/currency_type.dart';
import 'package:nour/src/core/utils/typedefs.dart';

/// Live Nisab for money in one currency (edge function `zakat-nisab`).
class ZakatCurrencyNisab extends Equatable {
  const ZakatCurrencyNisab({
    required this.goldPerGram,
    required this.silverPerGram,
    required this.nisabSilver,
    required this.nisabGold,
  });

  final double goldPerGram;
  final double silverPerGram;

  /// 595 g of silver: the operative threshold (lower, most beneficial to the
  /// poor), the one the calculator measures against.
  final double nisabSilver;

  /// 85 g of gold, for information.
  final double nisabGold;

  static double _d(Object? v) => (v as num?)?.toDouble() ?? 0;

  factory ZakatCurrencyNisab.fromJson(Json json) => ZakatCurrencyNisab(
    goldPerGram: _d(json['gold_per_gram']),
    silverPerGram: _d(json['silver_per_gram']),
    nisabSilver: _d(json['nisab_silver']),
    nisabGold: _d(json['nisab_gold']),
  );

  Json toJson() => {
    'gold_per_gram': goldPerGram,
    'silver_per_gram': silverPerGram,
    'nisab_silver': nisabSilver,
    'nisab_gold': nisabGold,
  };

  @override
  List<Object?> get props => [goldPerGram, silverPerGram, nisabSilver, nisabGold];
}

/// Nisab table for every supported currency, from live gold / silver spot
/// prices. [stale] is true when the server (or this device, offline) had to
/// fall back to the last known prices.
class ZakatNisabModel extends Equatable {
  const ZakatNisabModel({required this.currencies, this.updatedAt, this.stale = false});

  final Map<CurrencyType, ZakatCurrencyNisab> currencies;
  final DateTime? updatedAt;
  final bool stale;

  /// Operative (silver) Nisab in [currency], or null when unknown.
  double? nisabFor(CurrencyType currency) {
    final n = currencies[currency]?.nisabSilver;
    return n != null && n > 0 ? n : null;
  }

  factory ZakatNisabModel.fromJson(Json json) {
    final raw = (json['currencies'] as Map?)?.cast<String, dynamic>() ?? const {};
    final currencies = <CurrencyType, ZakatCurrencyNisab>{};
    for (final c in CurrencyType.values) {
      final v = raw[c.code];
      if (v is Map) currencies[c] = ZakatCurrencyNisab.fromJson(v.cast<String, dynamic>());
    }
    return ZakatNisabModel(
      currencies: currencies,
      updatedAt: DateTime.tryParse(json['updated_at'] as String? ?? ''),
      stale: json['stale'] == true,
    );
  }

  Json toJson() => {
    'updated_at': updatedAt?.toUtc().toIso8601String(),
    'stale': stale,
    'currencies': {for (final e in currencies.entries) e.key.code: e.value.toJson()},
  };

  ZakatNisabModel copyWith({bool? stale}) =>
      ZakatNisabModel(currencies: currencies, updatedAt: updatedAt, stale: stale ?? this.stale);

  @override
  List<Object?> get props => [currencies, updatedAt, stale];
}
