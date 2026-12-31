import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:multiple_result/multiple_result.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:nour/src/features/dhikr/data/datasources/dhikr_remote_datasource.dart';
import 'package:nour/src/features/dhikr/data/dhikr_repo.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_model.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_progress_model.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_tap_batch_model.dart';
import 'package:nour/src/features/dhikr/ui/state_management/dhikr_provider.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_sections_model.dart';

class _FakeRepo extends DhikrRepo {
  _FakeRepo() : super(remoteDatasource: DhikrRemoteDatasource());

  int server = 10;
  Completer<void>? gate;

  DhikrProgressModel get _row =>
      DhikrProgressModel(dhikrId: 1, currentCount: server, isCompleted: false, progressDate: DateTime.now());

  @override
  Future<SuccessOrError<List<DhikrModel>>> getDhikrs() async => const Result.success([
        DhikrModel(
          id: 1,
          arabicText: '',
          transcriptionEn: '',
          transcriptionFr: '',
          translationEn: '',
          translationFr: '',
          minCount: 33,
          ajr: 5,
          isActive: true,
        ),
      ]);
  @override
  Future<SuccessOrError<List<DhikrProgressModel>>> getTodayProgress() async {
    final row = _row;
    await gate?.future;
    return Result.success([row]);
  }

  @override
  Future<SuccessOrError<Map<int, int>>> getTodayDhikrAjr() async => const Result.success({});
  @override
  Future<SuccessOrError<DhikrProgressModel>> saveProgress({required int dhikrId, required int count}) async {
    server = count;
    return Result.success(_row);
  }

  @override
  Future<DhikrTapResult> addTapBatch(DhikrTapBatchModel batch) async {
    await gate?.future;
    server += batch.count;
    return DhikrTapResult.counted(server);
  }
}

void main() {
  late _FakeRepo repo;
  late DhikrPresenter presenter;
  DhikrTapBatchModel taps(int n, {DateTime? day}) =>
      DhikrTapBatchModel(id: 'b$n', dhikrId: 1, day: widgetDate(day ?? DateTime.now()), count: n);

  setUp(() async {
    repo = _FakeRepo();
    presenter = DhikrPresenter(repo: repo, appEvents: AppEvents());
    await presenter.init();
  });

  test('widget taps made while the dhikr page is open are not erased by its save', () async {
    // The page counted 5; the widget counted 3 in the meantime.
    repo.gate = Completer<void>();
    final sent = presenter.addWidgetTaps(taps(3));
    final saved = presenter.addProgress(dhikrId: 1, added: 5);
    repo.gate!.complete();
    await sent;
    expect(await saved, isTrue);
    expect(repo.server, 18);
    expect(presenter.state.currentCountOf(1), 18);
  });

  test('a reload started before the taps does not bring the old count back', () async {
    repo.gate = Completer<void>();
    final reload = presenter.refreshProgress();
    final sent = presenter.addWidgetTaps(taps(3));
    repo.gate!.complete();
    await Future.wait([reload, sent]);
    expect(presenter.state.currentCountOf(1), 13);
  });

  test("yesterday's taps don't change today's count", () async {
    await presenter.addWidgetTaps(taps(3, day: DateTime.now().subtract(const Duration(days: 1))));
    expect(presenter.state.currentCountOf(1), 10);
  });

  test('nothing to add, nothing to send', () async {
    expect(await presenter.addProgress(dhikrId: 1, added: 0), isTrue);
    expect(repo.server, 10);
  });
}
