import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';
import 'package:nour/src/features/dhikr/data/models/dhikr_tap_batch_model.dart';

import '../domain/home_widget_kind.dart';
import '../domain/widget_update_times.dart';
import 'datasources/home_widgets_local_datasource.dart';
import 'datasources/mosque_logo_remote_datasource.dart';
import 'models/home_widget_snapshot_model.dart';

final homeWidgetsRepoProvider = Provider(
  (ref) => HomeWidgetsRepo(
    local: ref.read(homeWidgetsLocalDataProvider),
    logos: ref.read(mosqueLogoRemoteDataProvider),
  ),
);

class HomeWidgetsRepo {
  HomeWidgetsRepo({required this.local, required this.logos});

  final HomeWidgetsLocalDatasource local;
  final MosqueLogoRemoteDatasource logos;

  bool get isSupported => local.isSupported;

  Future<SuccessOrError<HomeWidgetSnapshotModel?>> read() => Failure.exceptionsCatcher(local.read);

  Future<SuccessOrError<void>> write(HomeWidgetSnapshotModel snapshot) =>
      Failure.exceptionsCatcher(() => local.write(snapshot));

  /// Redraws the widgets of [kinds] from the stored snapshot and (re)arms their
  /// Android updates at every moment their content changes by itself.
  Future<SuccessOrError<void>> refreshNative(HomeWidgetSnapshotModel snapshot, Set<HomeWidgetKind> kinds) =>
      Failure.exceptionsCatcher(() async {
        await local.reload(kinds);
        await local.scheduleUpdates(widgetUpdateTimes(snapshot, kinds, DateTime.now()));
      });

  Future<SuccessOrError<String>> sessionFor(String userId) =>
      Failure.exceptionsCatcher(() => local.sessionFor(userId));

  Future<SuccessOrError<List<DhikrTapBatchModel>>> closeTaps(String session) =>
      Failure.exceptionsCatcher(() => local.closeTaps(session));

  Future<SuccessOrError<void>> deleteTaps(List<String> ids) => Failure.exceptionsCatcher(() => local.deleteTaps(ids));

  Future<SuccessOrError<void>> clearNative() => Failure.exceptionsCatcher(local.clearNative);

  /// Downloads, shrinks and stores the logo of the principal mosque.
  Future<SuccessOrError<void>> fetchLogo({required String url, required String name}) =>
      Failure.exceptionsCatcher(() async {
        final png = await logos.download(url);
        await local.saveLogo(name, png);
      });

  Future<SuccessOrError<void>> deleteLogo() => Failure.exceptionsCatcher(local.deleteLogo);

  void listenAudio(Future<void> Function() onStarted) => local.listenAudio(onStarted);

  Future<SuccessOrError<void>> stopAudio() => Failure.exceptionsCatcher(local.stopAudio);
}
