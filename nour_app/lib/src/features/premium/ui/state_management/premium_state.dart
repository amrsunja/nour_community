import 'package:equatable/equatable.dart';

import '../../data/models/paywall_package_model.dart';
import '../../data/models/premium_status_model.dart';

class PremiumState extends Equatable {
  const PremiumState({
    this.status = PremiumStatusModel.free,
    this.userId,
    this.isLoading = false,
    this.isActivating = false,
    this.clockSkew = Duration.zero,
    this.fromCache = false,
    this.offering,
    this.offeringLoading = false,
    this.offeringFailed = false,
  });

  final PremiumStatusModel status;

  /// Supabase user the status belongs to (cleared on session end).
  final String? userId;
  final bool isLoading;

  /// Purchase done, waiting for the server to confirm (≤ 10 s optimistic).
  final bool isActivating;

  /// serverNow − deviceNow at the last fetch.
  final Duration clockSkew;

  /// Status comes from the offline cache (≤ 72 h, never beyond expiry).
  final bool fromCache;

  /// Prefetched offering so paywalls open instantly (04 §3).
  final PaywallOfferingModel? offering;
  final bool offeringLoading;
  final bool offeringFailed;

  DateTime get serverNow => DateTime.now().toUtc().add(clockSkew);

  PremiumState copyWith({
    PremiumStatusModel? status,
    String? userId,
    bool? isLoading,
    bool? isActivating,
    Duration? clockSkew,
    bool? fromCache,
    PaywallOfferingModel? offering,
    bool? offeringLoading,
    bool? offeringFailed,
  }) =>
      PremiumState(
        status: status ?? this.status,
        userId: userId ?? this.userId,
        isLoading: isLoading ?? this.isLoading,
        isActivating: isActivating ?? this.isActivating,
        clockSkew: clockSkew ?? this.clockSkew,
        fromCache: fromCache ?? this.fromCache,
        offering: offering ?? this.offering,
        offeringLoading: offeringLoading ?? this.offeringLoading,
        offeringFailed: offeringFailed ?? this.offeringFailed,
      );

  @override
  List<Object?> get props => [
        status,
        userId,
        isLoading,
        isActivating,
        clockSkew,
        fromCache,
        offering,
        offeringLoading,
        offeringFailed,
      ];
}
