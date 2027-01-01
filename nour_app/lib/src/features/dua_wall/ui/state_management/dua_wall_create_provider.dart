import 'package:equatable/equatable.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/gen/app_localizations.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/dua_wall_repo.dart';
import '../../data/models/dua_wall_my_dua_model.dart';
import '../../domain/dua_wall_prefix.dart';
import '../../domain/dua_wall_report_reason.dart';

class DuaWallCreateState extends Equatable {
  const DuaWallCreateState({this.text = '', this.isAnonymous = true, this.isSubmitting = false, this.prefix});

  /// Full dua text, locked prefix included once the user started typing.
  final String text;
  final bool isAnonymous;
  final bool isSubmitting;

  /// Locked opening ("May Allah"…). Null only when editing an older dua that
  /// doesn't start with it.
  final DuaWallPrefix? prefix;

  /// Counted like the server: the whole text, prefix included.
  int get length => DuaWallRules.lengthOf(text);

  /// The words the user wrote after the prefix.
  String get userText => prefix?.userPart(text) ?? text;

  bool get isValid => DuaWallRules.isValid(text) && DuaWallRules.lengthOf(userText) >= DuaWallRules.minLength;
  bool get canSubmit => !isSubmitting && isValid;

  DuaWallCreateState copyWith({String? text, bool? isAnonymous, bool? isSubmitting}) => DuaWallCreateState(
    text: text ?? this.text,
    isAnonymous: isAnonymous ?? this.isAnonymous,
    isSubmitting: isSubmitting ?? this.isSubmitting,
    prefix: prefix,
  );

  @override
  List<Object?> get props => [text, isAnonymous, isSubmitting, prefix?.words];
}

/// App language code ("en", "fr"…), the language new duas are posted in.
String duaWallAppLanguage(Ref ref) => ref.read(l10nProvider).localeName.split(RegExp('[_-]')).first.toLowerCase();

/// "May Allah" in [language] (falls back to the app language).
DuaWallPrefix duaWallPrefixFor(Ref ref, String language) {
  try {
    return DuaWallPrefix(lookupAppLocalizations(Locale(language)).dua_wall_prefix);
  } catch (_) {
    return DuaWallPrefix(ref.read(l10nProvider).dua_wall_prefix);
  }
}

/// Create (editing == null) or edit a dua. Publishing is re-checked
/// server-side (Premium + one per local day).
final duaWallCreateProvider = StateNotifierProvider.autoDispose
    .family<DuaWallCreatePresenter, DuaWallCreateState, DuaWallMyDuaModel?>((ref, editing) {
      final prefix = duaWallPrefixFor(ref, editing?.language ?? duaWallAppLanguage(ref));
      return DuaWallCreatePresenter(
        ref: ref,
        repo: ref.read(duaWallRepoProvider),
        editing: editing,
        // An older dua that doesn't start with the prefix stays fully editable.
        prefix: editing == null || prefix.isIn(editing.body) ? prefix : null,
      );
    });

class DuaWallCreatePresenter extends Presenter<DuaWallCreateState> {
  DuaWallCreatePresenter({required this.ref, required this.repo, this.editing, DuaWallPrefix? prefix})
    : super(
        DuaWallCreateState(
          text: editing?.body ?? '',
          // Figma: "Anonymous" is the default choice.
          isAnonymous: editing?.isAnonymous ?? true,
          prefix: prefix,
        ),
      );

  final Ref ref;
  final DuaWallRepo repo;
  final DuaWallMyDuaModel? editing;

  bool get isEditing => editing != null;

  void setText(String text) => state = state.copyWith(text: text);
  void setAnonymous(bool value) => state = state.copyWith(isAnonymous: value);

  /// Returns the saved dua, or null on failure (error already shown).
  Future<DuaWallMyDuaModel?> submit() async {
    if (!state.canSubmit) return null;
    state = state.copyWith(isSubmitting: true);
    final language = duaWallAppLanguage(ref);
    final res = isEditing
        ? await repo.update(id: editing!.id, body: state.text, isAnonymous: state.isAnonymous)
        : await repo.post(body: state.text, isAnonymous: state.isAnonymous, language: language);
    if (!mounted) return null;
    state = state.copyWith(isSubmitting: false);
    return res.when(
      (dua) {
        ref.read(analyticsRepoProvider).trackDuaWall(
          isEditing ? AnalyticsEvents.duaWallEdited : AnalyticsEvents.duaWallPosted,
          {'anonymous': state.isAnonymous, 'length': state.length},
        );
        return dua;
      },
      (failure) {
        ref.read(appEventProvider).send(ShowErrorEvent(failure));
        return null;
      },
    );
  }
}
