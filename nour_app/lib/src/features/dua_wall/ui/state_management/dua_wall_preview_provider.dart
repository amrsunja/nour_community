import 'dart:ui' as ui;

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/talker/talker.dart';

import '../../data/dua_wall_repo.dart';
import '../../data/models/dua_wall_post_model.dart';

class DuaWallPreviewState extends Equatable {
  const DuaWallPreviewState({this.items = const [], this.isLoading = false, this.loaded = false});

  final List<DuaWallPostModel> items;
  final bool isLoading;

  /// At least one load finished (success or not).
  final bool loaded;

  DuaWallPreviewState copyWith({List<DuaWallPostModel>? items, bool? isLoading, bool? loaded}) =>
      DuaWallPreviewState(
        items: items ?? this.items,
        isLoading: isLoading ?? this.isLoading,
        loaded: loaded ?? this.loaded,
      );

  @override
  List<Object?> get props => [items, isLoading, loaded];
}

final duaWallPreviewProvider = StateNotifierProvider.autoDispose<DuaWallPreviewPresenter, DuaWallPreviewState>((ref) {
  return DuaWallPreviewPresenter(ref: ref, repo: ref.read(duaWallRepoProvider));
});

/// Dashboard teaser: the first [limit] duas of the wall (same server order as
/// the wall itself). Read-only: nothing is marked as seen from here. The
/// server re-checks Premium on every call; the dashboard only asks for it
/// when the user is Premium.
class DuaWallPreviewPresenter extends Presenter<DuaWallPreviewState> {
  DuaWallPreviewPresenter({required this.ref, required this.repo}) : super(const DuaWallPreviewState());

  final Ref ref;
  final DuaWallRepo repo;

  static const limit = 10;

  List<String> get _languages {
    final app = ref.read(l10nProvider).localeName.split(RegExp('[_-]')).first.toLowerCase();
    final device = ui.PlatformDispatcher.instance.locales.map((l) => l.languageCode.toLowerCase());
    return {app, ...device}.toList();
  }

  Future<void> load() async {
    if (state.isLoading) return;
    state = state.copyWith(isLoading: true);
    final res = await repo.feed(languages: _languages, sessionStart: DateTime.now(), limit: limit);
    if (!mounted) return;
    res.when(
      (list) => state = DuaWallPreviewState(items: list.take(limit).toList(), loaded: true),
      (failure) {
        talker.warning('dua wall preview: $failure');
        // Keep what we had; the section simply hides when empty.
        state = state.copyWith(isLoading: false, loaded: true);
      },
    );
  }
}
