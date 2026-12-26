import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:nour/src/core/utils/islamic_tools/islamic_tools.dart';
import 'package:nour/src/features/home_widgets/data/datasources/home_widgets_local_datasource.dart';
import 'package:nour/src/features/home_widgets/data/home_widgets_repo.dart';
import 'package:nour/src/features/home_widgets/data/models/home_widget_snapshot_model.dart';
import 'package:nour/src/features/home_widgets/ui/state_management/home_widgets_provider.dart';

class _FakeLocal extends HomeWidgetsLocalDatasource {
  HomeWidgetSnapshotModel? stored;
  final writes = <HomeWidgetSnapshotModel>[];
  final scheduled = <List<DateTime>>[];
  int reloads = 0;
  Completer<void>? writeGate;

  @override
  bool get isSupported => true;
  @override
  Future<HomeWidgetSnapshotModel?> read() async => stored;
  @override
  Future<void> write(HomeWidgetSnapshotModel snapshot) async {
    writes.add(snapshot);
    stored = snapshot;
    await writeGate?.future;
  }

  @override
  Future<void> reload() async => reloads++;
  @override
  Future<void> scheduleUpdates(List<DateTime> times) async => scheduled.add(times);
}

HomeWidgetSnapshotModel _snapshot({List<String> names = const ['Asr'], DateTime? generatedAt}) => HomeWidgetSnapshotModel(
      generatedAt: generatedAt ?? DateTime.now(),
      locale: 'en',
      rtl: false,
      strings: const WidgetStringsModel(nextPrayer: '', unlockTitle: '', unlockCta: '', refreshTitle: '', refreshCta: ''),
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

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

  setUp(() {
    local = _FakeLocal();
    load = (_) async => _snapshot();
    presenter = HomeWidgetsPresenter(
      repo: HomeWidgetsRepo(local: local),
      load: (previous) => load(previous),
      signedOut: () => _snapshot(names: const []),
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
}
