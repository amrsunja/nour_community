import 'package:equatable/equatable.dart';

/// Where the Quran player stopped (device-local, separate from the server
/// "continue reading" position). [ayahNumber] 0 is the basmala played before
/// a surah. [dismissed] is true once the user swiped the mini-player away: the
/// position is kept for the next "play" on that surah, but the mini-player
/// doesn't come back on the next launch.
class QuranListeningPositionModel extends Equatable {
  const QuranListeningPositionModel({
    required this.surahNumber,
    required this.ayahNumber,
    this.dismissed = false,
  });

  final int surahNumber;
  final int ayahNumber;
  final bool dismissed;

  factory QuranListeningPositionModel.fromJson(Map<String, dynamic> json) {
    return QuranListeningPositionModel(
      surahNumber: json['surah_number'] as int,
      ayahNumber: json['ayah_number'] as int,
      dismissed: json['dismissed'] as bool? ?? false,
    );
  }

  Map<String, dynamic> toJson() => {
        'surah_number': surahNumber,
        'ayah_number': ayahNumber,
        'dismissed': dismissed,
      };

  @override
  List<Object?> get props => [surahNumber, ayahNumber, dismissed];
}
