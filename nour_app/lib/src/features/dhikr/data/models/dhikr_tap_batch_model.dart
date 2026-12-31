import 'package:equatable/equatable.dart';

/// Taps counted on the home screen, waiting to be added to the server count.
/// [id] makes the call repeatable: the server applies a batch once.
class DhikrTapBatchModel extends Equatable {
  const DhikrTapBatchModel({required this.id, required this.dhikrId, required this.day, required this.count});

  final String id;
  final int dhikrId;

  /// Local date of the taps, `YYYY-MM-DD`.
  final String day;
  final int count;

  static DhikrTapBatchModel? fromMap(Map<dynamic, dynamic> map) {
    final id = map['id'], dhikrId = map['dhikrId'], day = map['day'], count = map['count'];
    if (id is! String || dhikrId is! int || day is! String || count is! int || count <= 0) return null;
    return DhikrTapBatchModel(id: id, dhikrId: dhikrId, day: day, count: count);
  }

  @override
  List<Object?> get props => [id, dhikrId, day, count];
}

enum DhikrTapOutcome {
  /// Counted, now or by an earlier call: [DhikrTapResult.count] is the total.
  counted,

  /// Refused for good (too old, unknown dhikr…): drop the batch.
  rejected,

  /// Not sent (offline, server error): try again later.
  retry,
}

class DhikrTapResult extends Equatable {
  const DhikrTapResult.counted(int this.count) : outcome = DhikrTapOutcome.counted;
  const DhikrTapResult.rejected()
      : outcome = DhikrTapOutcome.rejected,
        count = null;
  const DhikrTapResult.retry()
      : outcome = DhikrTapOutcome.retry,
        count = null;

  final DhikrTapOutcome outcome;
  final int? count;

  @override
  List<Object?> get props => [outcome, count];
}
