import 'dart:io';

/// Name of the store this device pays through, for subscription texts
/// (`{store}` placeholders). iOS users only read about the App Store and
/// Android users only about Google Play. Brand names: never translated.
String get appStoreName => Platform.isIOS ? 'App Store' : 'Google Play';
