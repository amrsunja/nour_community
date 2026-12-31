> **Nour fork of `sound_effect` 0.1.3** (GPL-3.0, see LICENSE).
> Only change: the iOS plugin no longer touches `AVAudioSession` (no forced
> `.ambient` category, no deactivation on background). The app owns the audio
> session in `lib/src/core/audio/app_audio_session.dart`, so the Quran player
> keeps playing with the screen locked.

# sound_effect

A Flutter plugin for playing sound effects with a simple API and the lowest
possible latency.

## Getting Started

Initialize the plugin, before using any of the other methods:

```dart
import 'package:sound_effect/sound_effect.dart';

void main() async {
  final _soundEffect = SoundEffect();
  await _soundEffect.initialize();
}
```

Load a sound effect, using a unique identifier and the path to the sound file:

```dart
Future<void> loadSound(String soundId) async {
  await _soundEffect.load(soundId, 'assets/sound_effect.mp3');
}
```

Play the sound effect:

```dart
Future<void> playSound(String soundId) async {
  await _soundEffect.play(soundId);
}
```

You can also play the sound effect with a custom volume:

```dart
_soundEffect.play('effect', volume: 0.5);
```

Release the loaded sounds when they are no longer needed:

```dart
_soundEffect.release();
```
