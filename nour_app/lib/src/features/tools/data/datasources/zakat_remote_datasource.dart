import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/network/supabase_client.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

import '../models/zakat_nisab_model.dart';

final zakatRemoteDataProvider = Provider((ref) => ZakatRemoteDatasource());

/// Live Nisab from our edge function `zakat-nisab` (gold / silver spot prices
/// and exchange rates, cached server-side). Replaces EsakoAPI, which is gone.
class ZakatRemoteDatasource {
  static const _fn = 'zakat-nisab';

  Future<ZakatNisabModel> fetchNisab() async {
    try {
      final res = await supabaseClient.functions.invoke(_fn);
      final data = res.data;
      if (data is! Map) {
        throw ServerException(type: .badRequest, messageKey: ApiErrorKey.zakatPricesUnavailable);
      }
      final model = ZakatNisabModel.fromJson(data.cast<String, dynamic>());
      if (model.currencies.isEmpty) {
        throw ServerException(type: .badRequest, messageKey: ApiErrorKey.zakatPricesUnavailable);
      }
      return model;
    } on ServerException {
      rethrow;
    } catch (e) {
      talker.warning('zakat-nisab failed: $e');
      throw ServerException(type: .badRequest, messageKey: ApiErrorKey.zakatPricesUnavailable);
    }
  }
}
