import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_tap_batch_model.dart';
import 'package:nour/src/features/home_widgets/data/datasources/home_widgets_local_datasource.dart';
import 'package:nour/src/features/home_widgets/data/datasources/mosque_logo_remote_datasource.dart';
import 'package:nour/src/features/home_widgets/data/home_widgets_repo.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_sections_model.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';
import 'package:nour/src/features/home_widgets/domain/home_widget_kind.dart';
import 'package:nour/src/features/home_widgets/ui/state_management/home_widgets_provider.dart';

class _FakeLocal extends HomeWidgetsLocalDatasource {
  HomeWidgetSnapshotModel? stored;
  final writes = <HomeWidgetSnapshotModel>[];
  final scheduled = <List<DateTime>>[];
  int reloads = 0;
  final reloadedKinds = <Set<HomeWidgetKind>>[];
  Completer<void>? writeGate;

  /// Native side: pending batches, and the step that fails.
  final native = <String, DhikrTapBatchModel>{};
  bool failWrite = false;
  bool failDelete = false;
  int cleared = 0;

  @override
  bool get isSupported => true;
  @override
  Future<HomeWidgetSnapshotModel?> read() async => stored;
  @override
  Future<void> write(HomeWidgetSnapshotModel snapshot) async {
    if (failWrite) throw Exception('disk full');
    writes.add(snapshot);
    stored = snapshot;
    await writeGate?.future;
  }

  @override
  Future<void> reload(Set<HomeWidgetKind> kinds) async {
    reloads++;
    reloadedKinds.add(kinds);
  }

  @override
  Future<void> scheduleUpdates(Map<String, List<DateTime>> times) async => scheduled.add([...times.values.expand((t) => t)]);
  @override
  Future<List<DhikrTapBatchModel>> closeTaps(String session) async => native.values.toList();
  @override
  Future<void> deleteTaps(List<String> ids) async {
    if (failDelete) throw Exception('killed');
    ids.forEach(native.remove);
  }

  @override
  Future<void> clearNative() async {
    cleared++;
    native.clear();
  }
}

/// Server side of `fn_widget_add_dhikr`: a batch id counts once.
class _FakeServer {
  int count = 10;
  final applied = <String>{};
  final calls = <String>[];
  DhikrTapResult? answer;

  Future<DhikrTapResult> add(DhikrTapBatchModel batch) async {
    calls.add(batch.id);
    if (answer != null) return answer!;
    if (applied.add(batch.id)) count += batch.count;
    return DhikrTapResult.counted(count);
  }
}

const _today = '2026-12-26';

WidgetTasbihModel _tasbih(int count, {List<String> applied = const []}) => WidgetTasbihModel(
      date: _today,
      session: 's1',
      items: [WidgetTasbihItemModel(id: 1, arabic: '', name: '', target: 33, ofLabel: '', count: count)],
      appliedBatches: applied,
    );

HomeWidgetSnapshotModel _snapshot({
  List<String> names = const ['Asr'],
  DateTime? generatedAt,
  WidgetTasbihModel? tasbih,
}) => HomeWidgetSnapshotModel(
      generatedAt: generatedAt ?? DateTime.now(),
      locale: 'en',
      rtl: false,
      strings: const WidgetStringsModel({}),
      tasbih: tasbih,
      premium: WidgetPremiumModel.inactive,
      prayers: [
        for (final n in names)
          WidgetPrayerModel(
            slot: PrayerSlot.asr,
            name: n,
            at: 1,
            label: '15:00',
            iqama: 0,
            utcOffsetMin: 0,
            source: WidgetPrayerSource.computed,
          ),
      ],
    );

void main() {
  late _FakeLocal local;
  late Future<HomeWidgetSnapshotModel?> Function(HomeWidgetSnapshotModel?) load;
  late HomeWidgetsPresenter presenter;
  late _FakeServer server;

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() {
    local = _FakeLocal();
    load = (_) async => _snapshot();
    server = _FakeServer();
    presenter = HomeWidgetsPresenter(
      repo: HomeWidgetsRepo(local: local, logos: MosqueLogoRemoteDatasource()),
      load: (previous) => load(previous),
      signedOut: () => _snapshot(names: const []),
      session: () async => 's1',
      sendTaps: (batch) => server.add(batch),
      debounce: Duration.zero,
    );
  });

  test('nothing happens before start or without a session', () async {
    presenter.schedule();
    await settle();
    expect(local.writes, isEmpty);

    load = (_) async => null;
    presenter.start();
    await settle();
    expect(local.writes, isEmpty);
    expect(local.reloads, 0);
  });

  test('unchanged content is not written again, but opening the app redraws', () async {
    presenter.start();
    await settle();
    expect(local.writes, hasLength(1));

    presenter.schedule();
    await settle();
    expect(local.writes, hasLength(1));
    expect(local.reloads, 1);

    presenter.onAppOpened();
    await settle();
    expect(local.writes, hasLength(1));
    expect(local.reloads, 2);
  });

  test('unchanged content is written once a day', () async {
    local.stored = _snapshot(generatedAt: DateTime.now().subtract(const Duration(days: 1)));
    presenter.start();
    await settle();
    expect(local.writes, hasLength(1));
  });

  test('a burst of triggers runs one sync', () async {
    presenter.start();
    presenter.schedule();
    presenter.schedule();
    await settle();
    expect(local.writes, hasLength(1));
  });

  test('logout while the snapshot is being built does not restore old data', () async {
    final gate = Completer<HomeWidgetSnapshotModel?>();
    load = (_) => gate.future;
    presenter.start();
    await settle();
    await presenter.clear();
    gate.complete(_snapshot(names: const ['previous user']));
    await settle();

    expect(local.writes, hasLength(1));
    expect(local.stored!.prayers, isEmpty);
    expect(local.scheduled.last, isEmpty);
  });

  test('logout during a write does not re-arm the updates', () async {
    local.writeGate = Completer<void>();
    presenter.start();
    await settle();
    final cleared = presenter.clear();
    local.writeGate!.complete();
    await cleared;
    await settle();

    expect(local.stored!.prayers, isEmpty);
    expect(local.scheduled, [isEmpty]);
    expect(presenter.state!.prayers, isEmpty);
  });

  group('tasbih taps', () {
    const batch = DhikrTapBatchModel(id: 'b1', dhikrId: 1, day: _today, count: 3);

    /// What the widget draws: server count + batches not in the snapshot.
    int shown() {
      final tasbih = local.stored!.tasbih!;
      return tasbih.items.single.count +
          [
            for (final b in local.native.values)
              if (!tasbih.appliedBatches.contains(b.id)) b.count,
          ].fold(0, (a, b) => a + b);
    }

    setUp(() {
      local.stored = _snapshot(tasbih: _tasbih(10));
      local.native['b1'] = batch;
      // Like the real loader: server count, ids carried over from `previous`.
      load = (previous) async =>
          _snapshot(tasbih: _tasbih(server.count, applied: previous?.tasbih?.appliedBatches ?? const []));
    });

    test('sent, written with their id, erased, then forgotten', () async {
      presenter.start();
      await settle();
      expect(server.count, 13);
      expect(local.native, isEmpty);
      expect(shown(), 13);
      expect(local.writes.first.tasbih, _tasbih(13, applied: ['b1']));

      presenter.schedule();
      await settle();
      expect(local.stored!.tasbih!.appliedBatches, isEmpty);
      expect(local.reloadedKinds.last, {HomeWidgetKind.tasbih});
      expect(server.calls, ['b1']);
    });

    test('offline: kept for later, still shown', () async {
      server.answer = const DhikrTapResult.retry();
      presenter.start();
      await settle();
      expect(local.native.keys, ['b1']);
      expect(shown(), 13);

      server.answer = null;
      presenter.schedule();
      await settle();
      expect((server.count, shown()), (13, 13));
    });

    test('app killed between the server answer and the snapshot', () async {
      local.failWrite = true;
      presenter.start();
      await settle();
      expect(server.count, 13);
      expect(local.native.keys, ['b1'], reason: 'erased only once the count is written');
      expect(shown(), 13);

      local.failWrite = false;
      presenter.schedule();
      await settle();
      expect((server.count, shown(), local.native.length), (13, 13, 0));
    });

    test('app killed between the snapshot and the native store', () async {
      local.failDelete = true;
      presenter.start();
      await settle();
      expect(local.native.keys, ['b1']);
      expect(shown(), 13);

      presenter.schedule();
      await settle();
      expect((server.count, shown()), (13, 13), reason: 'the id stays while the batch exists');

      local.failDelete = false;
      for (var i = 0; i < 2; i++) {
        presenter.schedule();
        await settle();
        expect((server.count, shown()), (13, 13));
      }
      expect(local.native, isEmpty);
      expect(local.stored!.tasbih!.appliedBatches, isEmpty);
    });

    test('refused for good: dropped', () async {
      server.answer = const DhikrTapResult.rejected();
      presenter.start();
      await settle();
      expect(local.native, isEmpty);
      expect(shown(), 10);
    });

    test('still sent when Premium has ended', () async {
      local.stored = _snapshot();
      load = (_) async => _snapshot();
      presenter.start();
      await settle();
      expect(server.count, 13);
      expect(local.native, isEmpty);
    });

    test('logout: sent first, then everything is erased', () async {
      load = (_) async => null;
      presenter.start();
      await settle();
      local.native['b2'] = const DhikrTapBatchModel(id: 'b2', dhikrId: 1, day: _today, count: 4);
      await presenter.flushBeforeSignOut();
      expect(server.count, 17);
      local.native['b3'] = const DhikrTapBatchModel(id: 'b3', dhikrId: 1, day: _today, count: 1);
      await presenter.clear();
      expect(local.native, isEmpty);
      expect(local.cleared, 1);
      expect(local.stored!.tasbih, isNull);
      expect(local.reloadedKinds.last, HomeWidgetKind.values.toSet());
    });

    test('logout does not wait for a server that never answers', () async {
      presenter.start();
      await settle();
      local.native['b2'] = batch;
      final stuck = HomeWidgetsPresenter(
        repo: presenter.repo,
        load: (_) async => null,
        signedOut: () => _snapshot(names: const []),
        session: () async => 's1',
        sendTaps: (_) => Completer<DhikrTapResult>().future,
        debounce: const Duration(hours: 1),
      )..start();
      await stuck.flushBeforeSignOut(timeout: const Duration(milliseconds: 10));
      stuck.dispose();
    });
  });
}
