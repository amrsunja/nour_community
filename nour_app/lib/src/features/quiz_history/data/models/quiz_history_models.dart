import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:nour/src/core/utils/typedefs.dart';

// Models of the Quiz History RPCs (migration 20261209000100_quiz_history.sql).
// Every value here comes from the server; the app never sends back ajr,
// stars or access decisions.

int _i(Object? v, [int fallback = 0]) => (v as num?)?.toInt() ?? fallback;
Json _m(Object? v) => (v as Map?)?.cast<String, dynamic>() ?? const {};
List<Json> _l(Object? v) => [for (final e in (v as List? ?? const [])) _m(e)];

/// A text stored as `{"en": "...", "fr": "...", ...}`. English is mandatory
/// server-side and is the fallback.
class QhText extends Equatable {
  const QhText(this.values);

  factory QhText.fromJson(Object? json) {
    if (json is String) return QhText({'en': json});
    return QhText({
      for (final e in _m(json).entries)
        if (e.value is String && (e.value as String).trim().isNotEmpty) e.key: e.value as String,
    });
  }

  static const empty = QhText({});

  final Map<String, String> values;

  bool get isEmpty => values.isEmpty;

  String of(String languageCode) =>
      values[languageCode] ?? values['en'] ?? (values.isEmpty ? '' : values.values.first);

  @override
  List<Object?> get props => [values];
}

/// Energy: lazily refilled server-side. [receivedAt] is the client clock when
/// the value arrived, so the countdown can run locally between two calls.
class QhEnergy extends Equatable {
  const QhEnergy({
    required this.energy,
    required this.max,
    required this.refillSeconds,
    required this.receivedAt,
    this.secondsToNext,
  });

  factory QhEnergy.fromJson(Json json) => QhEnergy(
    energy: _i(json['energy']),
    max: _i(json['max'], 3),
    refillSeconds: _i(json['refill_seconds'], 7200),
    secondsToNext: (json['seconds_to_next'] as num?)?.toInt(),
    receivedAt: DateTime.now(),
  );

  final int energy;
  final int max;
  final int refillSeconds;
  final int? secondsToNext;
  final DateTime receivedAt;

  /// Energy now, counting the refills since [receivedAt]. Display only: the
  /// server recomputes it when a level starts.
  int at(DateTime now) {
    if (energy >= max || secondsToNext == null) return energy.clamp(0, max);
    final elapsed = now.difference(receivedAt).inSeconds;
    if (elapsed < secondsToNext!) return energy;
    final steps = 1 + (elapsed - secondsToNext!) ~/ refillSeconds;
    return (energy + steps).clamp(0, max);
  }

  /// Time until the next point, or null when full.
  Duration? untilNext(DateTime now) {
    if (at(now) >= max || secondsToNext == null) return null;
    final elapsed = now.difference(receivedAt).inSeconds;
    var left = secondsToNext! - elapsed;
    while (left <= 0) {
      left += refillSeconds;
    }
    return Duration(seconds: left);
  }

  @override
  List<Object?> get props => [energy, max, refillSeconds, secondsToNext, receivedAt];
}

class QhUniverse extends Equatable {
  const QhUniverse({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.theme,
    required this.chapterCount,
    required this.levelCount,
    required this.levelsPassed,
    required this.stars,
  });

  factory QhUniverse.fromJson(Json json) => QhUniverse(
    id: json['id'] as String,
    title: QhText.fromJson(json['title']),
    subtitle: QhText.fromJson(json['subtitle']),
    theme: QhUniverseTheme.fromJson(_m(json['theme'])),
    chapterCount: _i(json['chapter_count']),
    levelCount: _i(json['level_count']),
    levelsPassed: _i(json['levels_passed']),
    stars: _i(json['stars']),
  );

  final String id;
  final QhText title;
  final QhText subtitle;
  final QhUniverseTheme theme;
  final int chapterCount;
  final int levelCount;
  final int levelsPassed;
  final int stars;

  double get progress => levelCount == 0 ? 0 : levelsPassed / levelCount;

  @override
  List<Object?> get props => [id, title, subtitle, theme, chapterCount, levelCount, levelsPassed, stars];
}

/// Look of a universe in the universes list: the art keywords of its floating
/// island and its colours.
class QhUniverseTheme extends Equatable {
  const QhUniverseTheme({this.island = const [], this.sky, this.ground});

  factory QhUniverseTheme.fromJson(Json json) => QhUniverseTheme(
    island: [for (final k in (json['island'] as List? ?? const [])) if (k is String) k],
    sky: json['sky'] as String?,
    ground: json['ground'] as String?,
  );

  final List<String> island;
  final String? sky;
  final String? ground;

  @override
  List<Object?> get props => [island, sky, ground];
}

enum QhLevelState {
  completed,
  current,
  available,
  locked,
  premium;

  static QhLevelState parse(Object? v) =>
      QhLevelState.values.firstWhere((s) => s.name == v, orElse: () => QhLevelState.locked);

  bool get playable => this == completed || this == current || this == available;
}

/// A started, unfinished attempt (resuming it costs no energy).
class QhRunningAttempt extends Equatable {
  const QhRunningAttempt({
    required this.id,
    required this.answered,
    required this.total,
    required this.earnedAjr,
    required this.maxAjr,
  });

  factory QhRunningAttempt.fromJson(Json json) => QhRunningAttempt(
    id: json['id'] as String,
    answered: _i(json['answered']),
    total: _i(json['total']),
    earnedAjr: _i(json['earned_ajr']),
    maxAjr: _i(json['max_ajr']),
  );

  final String id;
  final int answered;
  final int total;
  final int earnedAjr;
  final int maxAjr;

  @override
  List<Object?> get props => [id, answered, total, earnedAjr, maxAjr];
}

class QhLevel extends Equatable {
  const QhLevel({
    required this.id,
    required this.number,
    required this.globalIndex,
    required this.title,
    required this.questionCount,
    required this.maxAjr,
    required this.passAjr,
    required this.energyCost,
    required this.bestStars,
    required this.bestAjr,
    required this.passed,
    required this.state,
    this.attempt,
  });

  factory QhLevel.fromJson(Json json) => QhLevel(
    id: _i(json['id']),
    number: _i(json['number']),
    globalIndex: _i(json['global_index']),
    title: QhText.fromJson(json['title']),
    questionCount: _i(json['question_count']),
    maxAjr: _i(json['max_ajr']),
    passAjr: _i(json['pass_ajr']),
    energyCost: _i(json['energy_cost'], 1),
    bestStars: _i(json['best_stars']),
    bestAjr: _i(json['best_ajr']),
    passed: json['passed'] == true,
    state: QhLevelState.parse(json['state']),
    attempt: json['attempt'] is Map ? QhRunningAttempt.fromJson(_m(json['attempt'])) : null,
  );

  final int id;
  final int number;
  final int globalIndex;
  final QhText title;
  final int questionCount;
  final int maxAjr;
  final int passAjr;
  final int energyCost;
  final int bestStars;
  final int bestAjr;
  final bool passed;
  final QhLevelState state;
  final QhRunningAttempt? attempt;

  @override
  List<Object?> get props => [
    id,
    number,
    globalIndex,
    title,
    questionCount,
    maxAjr,
    passAjr,
    energyCost,
    bestStars,
    bestAjr,
    passed,
    state,
    attempt,
  ];
}

class QhChapter extends Equatable {
  const QhChapter({
    required this.id,
    required this.number,
    required this.title,
    required this.subtitle,
    required this.map,
    required this.levels,
  });

  factory QhChapter.fromJson(Json json) => QhChapter(
    id: _i(json['id']),
    number: _i(json['number']),
    title: QhText.fromJson(json['title']),
    subtitle: QhText.fromJson(json['subtitle']),
    map: _m(json['map']),
    levels: [for (final l in _l(json['levels'])) QhLevel.fromJson(l)],
  );

  final int id;
  final int number;
  final QhText title;
  final QhText subtitle;

  /// Scene of the chapter (UIMapScene.fromJson).
  final Json map;
  final List<QhLevel> levels;

  @override
  List<Object?> get props => [id, number, title, subtitle, map, levels];
}

class QhMap extends Equatable {
  const QhMap({
    required this.universeId,
    required this.title,
    required this.subtitle,
    required this.universeMap,
    required this.isPremium,
    required this.freeLevels,
    this.previewLevels = 3,
    required this.totalLevels,
    required this.frontier,
    required this.revealUntil,
    required this.energy,
    required this.chapters,
  });

  factory QhMap.fromJson(Json json) {
    final u = _m(json['universe']);
    return QhMap(
      universeId: u['id'] as String? ?? '',
      title: QhText.fromJson(u['title']),
      subtitle: QhText.fromJson(u['subtitle']),
      universeMap: _m(u['map']),
      isPremium: json['is_premium'] == true,
      freeLevels: _i(json['free_levels'], 3),
      previewLevels: _i(json['preview_levels'], 3),
      totalLevels: _i(json['total_levels']),
      frontier: _i(json['frontier'], 1),
      revealUntil: _i(json['reveal_until']),
      energy: QhEnergy.fromJson(_m(json['energy'])),
      chapters: [for (final c in _l(json['chapters'])) QhChapter.fromJson(c)],
    );
  }

  final String universeId;
  final QhText title;
  final QhText subtitle;

  /// Universe-wide scene (UIMapUniverseScene.fromJson): sky cap…
  final Json universeMap;
  final bool isPremium;
  final int freeLevels;

  /// Greyed levels shown to free users after the free ones.
  final int previewLevels;
  final int totalLevels;

  /// Global index of the first level not passed yet (total + 1 when done).
  final int frontier;

  /// Levels 1..revealUntil are revealed by the server (playable ones and a
  /// few locked ones ahead). Moves one level at a time.
  final int revealUntil;

  /// Levels the clouds part for at once.
  static const int cloudStep = 3;

  /// Levels 1..cloudsUntil are out of the clouds: [revealUntil] rounded up so
  /// that, past the free + preview levels, the clouds move [cloudStep] levels
  /// at a time instead of one by one. The extra levels stay locked.
  int get cloudsUntil {
    final base = freeLevels + previewLevels;
    if (revealUntil <= base) return revealUntil;
    final steps = ((revealUntil - base) / cloudStep).ceil();
    return math.min(totalLevels, base + steps * cloudStep);
  }
  final QhEnergy energy;
  final List<QhChapter> chapters;

  Iterable<QhLevel> get levels => chapters.expand((c) => c.levels);

  QhLevel? levelAt(int globalIndex) {
    for (final l in levels) {
      if (l.globalIndex == globalIndex) return l;
    }
    return null;
  }

  QhChapter? chapterOf(int levelId) {
    for (final c in chapters) {
      if (c.levels.any((l) => l.id == levelId)) return c;
    }
    return null;
  }

  QhMap copyWith({QhEnergy? energy}) => QhMap(
    universeId: universeId,
    title: title,
    subtitle: subtitle,
    universeMap: universeMap,
    isPremium: isPremium,
    freeLevels: freeLevels,
    previewLevels: previewLevels,
    totalLevels: totalLevels,
    frontier: frontier,
    revealUntil: revealUntil,
    energy: energy ?? this.energy,
    chapters: chapters,
  );

  @override
  List<Object?> get props => [
    universeId,
    title,
    subtitle,
    universeMap,
    isPremium,
    freeLevels,
    previewLevels,
    totalLevels,
    frontier,
    revealUntil,
    energy,
    chapters,
  ];
}

class QhAnswer extends Equatable {
  const QhAnswer({
    required this.selected,
    required this.correctOption,
    required this.correct,
    this.explanation = QhText.empty,
    this.ajr = 0,
  });

  factory QhAnswer.fromJson(Json json) => QhAnswer(
    selected: _i(json['selected']),
    correctOption: _i(json['correct_option']),
    correct: json['correct'] == true,
    explanation: QhText.fromJson(json['explanation']),
    ajr: _i(json['ajr']),
  );

  /// 1-based, like the options' display order (A = 1).
  final int selected;
  final int correctOption;
  final bool correct;
  final QhText explanation;
  final int ajr;

  @override
  List<Object?> get props => [selected, correctOption, correct, explanation, ajr];
}

class QhQuestion extends Equatable {
  const QhQuestion({
    required this.id,
    required this.prompt,
    required this.options,
    required this.ajr,
    this.promptAfter = QhText.empty,
    this.arabicText,
    this.transliteration,
    this.audioUrl,
    this.answer,
  });

  factory QhQuestion.fromJson(Json json) => QhQuestion(
    id: _i(json['id']),
    prompt: QhText.fromJson(json['prompt']),
    promptAfter: QhText.fromJson(json['prompt_after']),
    arabicText: (json['arabic_text'] as String?)?.trim().isEmpty == true ? null : json['arabic_text'] as String?,
    transliteration:
        (json['transliteration'] as String?)?.trim().isEmpty == true ? null : json['transliteration'] as String?,
    audioUrl: json['audio_url'] as String?,
    options: [for (final o in (json['options'] as List? ?? const [])) QhText.fromJson(o)],
    ajr: _i(json['ajr'], 5),
    answer: json['answer'] is Map ? QhAnswer.fromJson(_m(json['answer'])) : null,
  );

  final int id;
  final QhText prompt;
  final QhText promptAfter;
  final String? arabicText;
  final String? transliteration;
  final String? audioUrl;
  final List<QhText> options;
  final int ajr;
  final QhAnswer? answer;

  QhQuestion withAnswer(QhAnswer a) => QhQuestion(
    id: id,
    prompt: prompt,
    promptAfter: promptAfter,
    arabicText: arabicText,
    transliteration: transliteration,
    audioUrl: audioUrl,
    options: options,
    ajr: ajr,
    answer: a,
  );

  @override
  List<Object?> get props => [id, prompt, promptAfter, arabicText, transliteration, audioUrl, options, ajr, answer];
}

class QhAttemptLevel extends Equatable {
  const QhAttemptLevel({
    required this.id,
    required this.number,
    required this.title,
    required this.chapterNumber,
    required this.chapterTitle,
    required this.globalIndex,
    required this.passAjr,
  });

  factory QhAttemptLevel.fromJson(Json json) => QhAttemptLevel(
    id: _i(json['id']),
    number: _i(json['number']),
    title: QhText.fromJson(json['title']),
    chapterNumber: _i(json['chapter_number']),
    chapterTitle: QhText.fromJson(json['chapter_title']),
    globalIndex: _i(json['global_index']),
    passAjr: _i(json['pass_ajr']),
  );

  final int id;
  final int number;
  final QhText title;
  final int chapterNumber;
  final QhText chapterTitle;
  final int globalIndex;
  final int passAjr;

  @override
  List<Object?> get props => [id, number, title, chapterNumber, chapterTitle, globalIndex, passAjr];
}

/// fn_qh_start_level: the attempt with its questions (answered ones carry
/// their correction, so a resumed game shows them as done).
class QhAttempt extends Equatable {
  const QhAttempt({
    required this.id,
    required this.levelId,
    required this.total,
    required this.answered,
    required this.correctCount,
    required this.earnedAjr,
    required this.maxAjr,
    required this.questions,
    required this.resumed,
    required this.level,
    this.energy,
  });

  factory QhAttempt.fromJson(Json json) => QhAttempt(
    id: json['attempt_id'] as String,
    levelId: _i(json['level_id']),
    total: _i(json['total']),
    answered: _i(json['answered']),
    correctCount: _i(json['correct_count']),
    earnedAjr: _i(json['earned_ajr']),
    maxAjr: _i(json['max_ajr']),
    questions: [for (final q in _l(json['questions'])) QhQuestion.fromJson(q)],
    resumed: json['resumed'] == true,
    level: QhAttemptLevel.fromJson(_m(json['level'])),
    energy: json['energy'] is Map ? QhEnergy.fromJson(_m(json['energy'])) : null,
  );

  final String id;
  final int levelId;
  final int total;
  final int answered;
  final int correctCount;
  final int earnedAjr;
  final int maxAjr;
  final List<QhQuestion> questions;
  final bool resumed;
  final QhAttemptLevel level;
  final QhEnergy? energy;

  @override
  List<Object?> get props => [
    id,
    levelId,
    total,
    answered,
    correctCount,
    earnedAjr,
    maxAjr,
    questions,
    resumed,
    level,
    energy,
  ];
}

/// fn_qh_answer.
class QhAnswerResult extends Equatable {
  const QhAnswerResult({
    required this.questionId,
    required this.answer,
    required this.answered,
    required this.total,
    required this.correctCount,
    required this.earnedAjr,
    required this.isLast,
  });

  factory QhAnswerResult.fromJson(Json json) => QhAnswerResult(
    questionId: _i(json['question_id']),
    answer: QhAnswer.fromJson(json),
    answered: _i(json['answered']),
    total: _i(json['total']),
    correctCount: _i(json['correct_count']),
    earnedAjr: _i(json['earned_ajr']),
    isLast: json['is_last'] == true,
  );

  final int questionId;
  final QhAnswer answer;
  final int answered;
  final int total;
  final int correctCount;
  final int earnedAjr;
  final bool isLast;

  @override
  List<Object?> get props => [questionId, answer, answered, total, correctCount, earnedAjr, isLast];
}

/// fn_qh_finish.
class QhFinishResult extends Equatable {
  const QhFinishResult({
    required this.levelId,
    required this.passed,
    required this.stars,
    required this.correctCount,
    required this.total,
    required this.earnedAjr,
    required this.awardedAjr,
    required this.maxAjr,
    required this.passAjr,
    required this.newlyPassed,
    required this.chapterCompleted,
    this.nextLevelId,
    this.nextRequiresPremium = false,
    this.energy,
  });

  factory QhFinishResult.fromJson(Json json) {
    final next = json['next_level'] is Map ? _m(json['next_level']) : null;
    return QhFinishResult(
      levelId: _i(json['level_id']),
      passed: json['passed'] == true,
      stars: _i(json['stars']),
      correctCount: _i(json['correct_count']),
      total: _i(json['total']),
      earnedAjr: _i(json['earned_ajr']),
      awardedAjr: _i(json['awarded_ajr']),
      maxAjr: _i(json['max_ajr']),
      passAjr: _i(json['pass_ajr']),
      newlyPassed: json['newly_passed'] == true,
      chapterCompleted: json['chapter_completed'] == true,
      nextLevelId: next == null ? null : _i(next['id']),
      nextRequiresPremium: next?['requires_premium'] == true,
      energy: json['energy'] is Map ? QhEnergy.fromJson(_m(json['energy'])) : null,
    );
  }

  final int levelId;
  final bool passed;
  final int stars;
  final int correctCount;
  final int total;
  final int earnedAjr;
  final int awardedAjr;
  final int maxAjr;
  final int passAjr;
  final bool newlyPassed;
  final bool chapterCompleted;
  final int? nextLevelId;
  final bool nextRequiresPremium;
  final QhEnergy? energy;

  @override
  List<Object?> get props => [
    levelId,
    passed,
    stars,
    correctCount,
    total,
    earnedAjr,
    awardedAjr,
    maxAjr,
    passAjr,
    newlyPassed,
    chapterCompleted,
    nextLevelId,
    nextRequiresPremium,
    energy,
  ];
}
