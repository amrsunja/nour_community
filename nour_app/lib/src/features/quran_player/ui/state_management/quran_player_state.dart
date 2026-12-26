import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';

class QuranPlayerState extends Equatable {
  const QuranPlayerState({
    this.isActive = false,
    this.surahNumber = 1,
    this.ayahNumber = 1,
    this.reciter = ReciterType.defaultReciter,
    this.isPlaying = false,
    this.isLoading = false,
    this.hasError = false,
    this.position = Duration.zero,
    this.duration,
    this.volume = 1,
  });

  /// A listening session exists: the mini-player is shown.
  final bool isActive;
  final int surahNumber;

  /// Current ayah, `0` while the basmala that opens the surah plays.
  final int ayahNumber;
  final ReciterType reciter;
  final bool isPlaying;

  /// Loading or buffering the current ayah.
  final bool isLoading;

  /// Playback stopped on an error (usually the network). Retried
  /// automatically when the connection comes back.
  final bool hasError;

  /// Position / duration inside the current ayah file.
  final Duration position;
  final Duration? duration;

  /// Player volume (0..1), not the system volume.
  final double volume;

  bool get isBasmala => ayahNumber == 0;

  int get versesCount => QuranTool.getVersesCount(surahNumber);

  /// The surah opens with a recited basmala (every surah but 1 and 9).
  bool get hasBasmala => surahNumber != 1 && surahNumber != 9;

  /// Progress through the whole surah (0..1): finished ayahs plus the part of
  /// the current one already recited.
  double get surahProgress {
    final total = versesCount;
    if (total <= 0 || ayahNumber <= 0) return 0;
    final d = duration?.inMilliseconds ?? 0;
    final inAyah = d <= 0 ? 0.0 : (position.inMilliseconds / d).clamp(0.0, 1.0);
    return ((ayahNumber - 1 + inAyah) / total).clamp(0.0, 1.0);
  }

  bool get hasNextSurah => surahNumber < QuranTool.totalSurahs;
  bool get hasPreviousSurah => surahNumber > 1;

  QuranPlayerState copyWith({
    bool? isActive,
    int? surahNumber,
    int? ayahNumber,
    ReciterType? reciter,
    bool? isPlaying,
    bool? isLoading,
    bool? hasError,
    Duration? position,
    Object? duration = _sentinel,
    double? volume,
  }) {
    return QuranPlayerState(
      isActive: isActive ?? this.isActive,
      surahNumber: surahNumber ?? this.surahNumber,
      ayahNumber: ayahNumber ?? this.ayahNumber,
      reciter: reciter ?? this.reciter,
      isPlaying: isPlaying ?? this.isPlaying,
      isLoading: isLoading ?? this.isLoading,
      hasError: hasError ?? this.hasError,
      position: position ?? this.position,
      duration: identical(duration, _sentinel) ? this.duration : duration as Duration?,
      volume: volume ?? this.volume,
    );
  }

  static const _sentinel = Object();

  @override
  List<Object?> get props => [
    isActive,
    surahNumber,
    ayahNumber,
    reciter,
    isPlaying,
    isLoading,
    hasError,
    position,
    duration,
    volume,
  ];
}
