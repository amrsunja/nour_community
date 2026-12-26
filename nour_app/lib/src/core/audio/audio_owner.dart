import 'dart:async';

import 'package:hooks_riverpod/hooks_riverpod.dart';

/// Who currently drives the single, app-wide `AudioPlayer`.
///
/// `just_audio_background` supports only one player instance, so the two
/// players of the app are two *controllers* sharing that engine:
///  - [clip]: one-shot recitations (ayah, dua, hadith, reciter previews),
///    owned by `AudioPlayerPresenter`.
///  - [quran]: the Quran surah player (playlist, mini-player, lock screen),
///    owned by `QuranPlayerPresenter`.
///
/// A controller claims the engine before loading a source; the other one is
/// told and steps back (the Quran player stays visible, paused, and reloads
/// its playlist when resumed).
enum AudioOwner { none, clip, quran }

final audioOwnerProvider = Provider<AudioOwnerController>((ref) {
  final controller = AudioOwnerController();
  ref.onDispose(controller.dispose);
  return controller;
});

class AudioOwnerController {
  final _controller = StreamController<AudioOwner>.broadcast(sync: true);
  AudioOwner _owner = AudioOwner.none;

  AudioOwner get owner => _owner;

  /// Emits every change of owner (synchronously, before the new owner loads
  /// its source).
  Stream<AudioOwner> get changes => _controller.stream;

  bool isOwnedBy(AudioOwner owner) => _owner == owner;

  void claim(AudioOwner owner) {
    if (_owner == owner) return;
    _owner = owner;
    _controller.add(owner);
  }

  /// Gives the engine back, only if [owner] still holds it.
  void release(AudioOwner owner) {
    if (_owner != owner) return;
    _owner = AudioOwner.none;
    _controller.add(AudioOwner.none);
  }

  void dispose() => _controller.close();
}
