import 'dart:convert';

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/quran_listening_position_model.dart';

final quranPlayerLocalDataProvider = Provider((ref) => QuranPlayerLocalDatasource());

/// Last listening position of the Quran player (nothing personal: a surah and
/// an ayah number), so the player resumes where the user stopped.
class QuranPlayerLocalDatasource {
  static const _key = 'quran_player_position';

  Future<QuranListeningPositionModel?> read() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_key);
      if (raw == null) return null;
      return QuranListeningPositionModel.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (e) {
      talker.warning('quran player position unreadable: $e');
      return null;
    }
  }

  Future<void> write(QuranListeningPositionModel model) async {
    try {
      await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(model.toJson()));
    } catch (e) {
      talker.warning('quran player position write failed: $e');
    }
  }
}
