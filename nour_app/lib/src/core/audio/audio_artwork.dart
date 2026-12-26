import 'dart:io';

import 'package:flutter/services.dart' show rootBundle;
import 'package:nour/gen/assets.gen.dart';
import 'package:nour/src/core/utils/talker/talker.dart';
import 'package:path_provider/path_provider.dart';

/// Lock-screen / notification artwork. `MediaItem.artUri` must be a file or
/// http URI (not a Flutter asset), so the bundled Nour visual is copied once
/// to the app support directory.
abstract final class AudioArtwork {
  static Uri? _nour;

  static Future<Uri?> nour() async {
    if (_nour != null) return _nour;
    try {
      final dir = await getApplicationSupportDirectory();
      final file = File('${dir.path}/nour_audio_artwork.png');
      if (!await file.exists()) {
        final data = await rootBundle.load(Assets.images.quranPlayerArtwork.path);
        await file.writeAsBytes(data.buffer.asUint8List(), flush: true);
      }
      return _nour = Uri.file(file.path);
    } catch (e, st) {
      talker.handle(e, st, 'AudioArtwork.nour');
      return null;
    }
  }
}
