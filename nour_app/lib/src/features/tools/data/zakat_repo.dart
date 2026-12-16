import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:multiple_result/multiple_result.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import 'datasources/zakat_local_datasource.dart';
import 'datasources/zakat_remote_datasource.dart';
import 'models/zakat_nisab_model.dart';

final zakatRepoProvider = Provider(
  (ref) => ZakatRepo(
    remote: ref.read(zakatRemoteDataProvider),
    local: ref.read(zakatLocalDataProvider),
  ),
);

class ZakatRepo {
  ZakatRepo({required this.remote, required this.local});

  final ZakatRemoteDatasource remote;
  final ZakatLocalDatasource local;

  /// Live Nisab table; cached on success. Offline, the last cached table is
  /// returned marked `stale`; with no cache, the failure.
  Future<SuccessOrError<ZakatNisabModel>> getNisab() async {
    final res = await Failure.exceptionsCatcher(remote.fetchNisab);
    if (res.isSuccess()) {
      await local.write(res.tryGetSuccess()!);
      return res;
    }
    final cached = await local.read();
    if (cached != null && cached.currencies.isNotEmpty) return Success(cached.copyWith(stale: true));
    return res;
  }
}
