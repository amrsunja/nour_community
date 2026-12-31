import 'package:nour/src/core/utils/enums/reciter_type.dart';
import 'package:nour/src/core/utils/islamic_tools/quran_tool.dart';

import '../data/models/home_widget_sections_model.dart';

/// Days of verses prepared in advance, so the widget works offline.
const widgetAyahDays = 30;

/// Days whose transliteration is downloaded (it isn't bundled).
const widgetTransliterationDays = 7;

const _localizedNames = {'ar', 'fr', 'tr', 'ru'};

/// Verse of the day for each of the next UTC days, the same as the Daily Ayah
/// page (`QuranTool.getDailyVerse`).
///
/// [previous] gives back the transliterations already downloaded.
List<WidgetAyahModel> buildWidgetAyahs({
  required DateTime now,
  required String langCode,
  required bool rtl,
  required ReciterType reciter,
  required List<WidgetAyahModel> previous,
  int days = widgetAyahDays,
}) {
  final utc = now.toUtc();
  final arabic = langCode == 'ar';
  return [
    for (var i = 0; i < days; i++)
      _ayahOf(DateTime.utc(utc.year, utc.month, utc.day + i), langCode, rtl, arabic, reciter, previous),
  ];
}

WidgetAyahModel _ayahOf(
  DateTime date,
  String langCode,
  bool rtl,
  bool arabic,
  ReciterType reciter,
  List<WidgetAyahModel> previous,
) {
  final verse = QuranTool.getDailyVerse(date: date);
  final surah = QuranTool.getSurah(verse.surahNumber);
  final numbers = '${verse.surahNumber}:${verse.verseNumber}';
  String? transliteration;
  if (!arabic) {
    for (final p in previous) {
      if (p.surah == verse.surahNumber && p.ayah == verse.verseNumber && p.transliteration != null) {
        transliteration = p.transliteration;
        break;
      }
    }
  }
  return WidgetAyahModel(
    day: date.millisecondsSinceEpoch ~/ Duration.millisecondsPerDay,
    surah: verse.surahNumber,
    ayah: verse.verseNumber,
    // Short transliterated name ("Ash-Sharh") where the app has no localized
    // one: the English meaning would not fit next to the title.
    // Isolated in right-to-left languages, so "94:6" isn't shown as "6:94".
    reference: '${_localizedNames.contains(langCode) ? QuranTool.localizedSurahName(surah, langCode) : surah.name} · ${rtl ? '\u2066$numbers\u2069' : numbers}',
    arabic: verse.textWithoutSymbols,
    translation: arabic
        ? null
        : QuranTool.getVerseTranslation(verse.surahNumber, verse.verseNumber, langCode: langCode).trim(),
    transliteration: transliteration,
    audioUrl: QuranTool.getVerseAudioUrl(verse.surahNumber, verse.verseNumber, reciter: reciter),
  );
}

/// Surahs still to download for the next [widgetTransliterationDays] days.
Set<int> missingTransliterationSurahs(List<WidgetAyahModel> ayahs) => {
      for (final a in ayahs.take(widgetTransliterationDays))
        if (a.transliteration == null) a.surah,
    };
