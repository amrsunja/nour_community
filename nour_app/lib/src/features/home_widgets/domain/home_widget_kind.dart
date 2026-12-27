/// The four native widgets (docs/HOME_PREMIUM_WIDGETS_IMPLEMENTATION.md §4.1).
/// iOS has one kind with several sizes, Android one receiver per size.
enum HomeWidgetKind {
  prayer('NourPrayerWidget', ['PrayerSmall', 'PrayerMedium', 'PrayerLarge']),
  ayah('NourAyahWidget', ['AyahMedium', 'AyahLarge']),
  tasbih('NourTasbihWidget', ['TasbihSmall', 'TasbihMedium', 'TasbihLarge']),
  streak('NourStreakWidget', ['StreakSmall', 'StreakMedium']);

  const HomeWidgetKind(this.iosKind, this._androidNames);

  final String iosKind;
  final List<String> _androidNames;

  List<String> get androidReceivers =>
      [for (final name in _androidNames) 'com.nourcommunity.nour.widgets.${name}WidgetReceiver'];
}
