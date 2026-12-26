import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasources/home_widgets_local_datasource.dart';
import 'models/home_widget_snapshot_model.dart';

final homeWidgetsRepoProvider = Provider(
  (ref) => HomeWidgetsRepo(local: ref.read(homeWidgetsLocalDataProvider)),
);

class HomeWidgetsRepo {
  HomeWidgetsRepo({required this.local});

  final HomeWidgetsLocalDatasource local;

  bool get isSupported => local.isSupported;

  Future<SuccessOrError<HomeWidgetSnapshotModel?>> read() => Failure.exceptionsCatcher(local.read);

  Future<SuccessOrError<void>> write(HomeWidgetSnapshotModel snapshot) =>
      Failure.exceptionsCatcher(() => local.write(snapshot));

  /// Redraws the widgets from the stored snapshot and (re)arms the Android
  /// updates at every upcoming prayer of [snapshot].
  Future<SuccessOrError<void>> refreshNative(HomeWidgetSnapshotModel snapshot) => Failure.exceptionsCatcher(() async {
        await local.reload();
        await local.scheduleUpdates([
          for (final p in snapshot.prayers) DateTime.fromMillisecondsSinceEpoch(p.at),
        ]);
      });
}
