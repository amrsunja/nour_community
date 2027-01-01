import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/utils/typedefs.dart';

import '../domain/legal_context.dart';
import 'datasources/legal_remote_datasource.dart';

final legalRepoProvider = Provider((ref) => LegalRepo(remote: ref.read(legalRemoteDataProvider)));

class LegalRepo {
  LegalRepo({required this.remote});

  final LegalRemoteDatasource remote;

  Future<SuccessOrError<String>> acceptTerms({required LegalContext context, String? locale}) =>
      Failure.exceptionsCatcher(() => remote.acceptTerms(context: context, locale: locale));
}
