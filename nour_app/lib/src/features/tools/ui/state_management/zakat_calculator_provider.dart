import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/enums/currency_type.dart';
import 'package:nour/src/core/utils/islamic_tools/zakat_tool.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:nour/src/features/tools/data/zakat_repo.dart';

import 'zakat_calculator_state.dart';

final zakatCalculatorProvider =
    StateNotifierProvider<ZakatCalculatorPresenter, ZakatCalculatorState>((ref) {
  return ZakatCalculatorPresenter(ref.read(zakatRepoProvider));
});

/// The Nisab table (live gold / silver prices, every currency) is fetched once
/// per screen; every input or currency change is then computed locally and
/// instantly.
class ZakatCalculatorPresenter extends Presenter<ZakatCalculatorState> {
  ZakatCalculatorPresenter(this._repo) : super(const ZakatCalculatorState());

  final ZakatRepo _repo;

  bool _fetching = false;

  void init() {
    state = state.copyWith(ready: true);
    _recompute();
    if (state.nisab == null || state.nisab!.stale) _fetchNisab();
  }

  // ── Field setters ─────────────────────────────────────────────────────────
  void setCurrency(CurrencyType c) => _set(state.copyWith(currency: c));

  void setGold(double v) => _set(state.copyWith(gold: v));
  void setSilver(double v) => _set(state.copyWith(silver: v));
  void setOther(double v) => _set(state.copyWith(other: v));
  void setCash(double v) => _set(state.copyWith(cash: v));
  void setSavings(double v) => _set(state.copyWith(savings: v));
  void setInvestments(double v) => _set(state.copyWith(investments: v));
  void setLoansGiven(double v) => _set(state.copyWith(loansGiven: v));
  void setPersonalDebts(double v) => _set(state.copyWith(personalDebts: v));
  void setBillsDue(double v) => _set(state.copyWith(billsDue: v));

  /// Clears every input back to zero (keeps the currency and the Nisab).
  void reset() {
    _set(ZakatCalculatorState(
      ready: state.ready,
      currency: state.currency,
      nisab: state.nisab,
      loading: state.loading,
      apiError: state.apiError,
    ));
  }

  void _set(ZakatCalculatorState next) {
    state = next;
    _recompute();
  }

  void _recompute() {
    final nisab = state.nisab;
    state = state.copyWith(
      result: ZakatTool.calculate(
        state.input,
        nisab: nisab?.nisabFor(state.currency),
        live: nisab != null && !nisab.stale,
      ),
    );
  }

  Future<void> _fetchNisab() async {
    if (_fetching) return;
    _fetching = true;
    state = state.copyWith(loading: true);
    final res = await _repo.getNisab();
    _fetching = false;
    if (!mounted) return;

    res.when(
      (nisab) => state = state.copyWith(nisab: nisab, loading: false, apiError: nisab.stale),
      (failure) {
        talker.warning('Zakat Nisab unavailable: $failure');
        state = state.copyWith(loading: false, apiError: true);
      },
    );
    _recompute();
  }
}
