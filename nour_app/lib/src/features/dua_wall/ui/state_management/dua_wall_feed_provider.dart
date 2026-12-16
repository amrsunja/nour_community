import 'dart:async';
import 'dart:ui' as ui;

import 'package:equatable/equatable.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:internet_connection_checker_plus/internet_connection_checker_plus.dart';
import 'package:nour/src/core/errors/exceptions/server/server_exception.dart';
import 'package:nour/src/core/errors/failures/failures.dart';
import 'package:nour/src/core/locale/l10n.dart';
import 'package:nour/src/core/providers/network/internet_provider.dart';
import 'package:nour/src/core/utils/state_management/app_events.dart';
import 'package:nour/src/core/utils/state_management/presenter.dart';
import 'package:nour/src/core/utils/state_management/single_events.dart';
import 'package:nour/src/features/analytics/data/analytics_repo.dart';
import 'package:nour/src/features/analytics/data/constants/analytics_events.dart';

import '../../data/dua_wall_repo.dart';
import '../../data/models/dua_wall_my_dua_model.dart';
import '../../data/models/dua_wall_post_model.dart';
import '../../domain/dua_wall_report_reason.dart';

/// A failure caused by the network (no connection, DNS, timeout).
bool isDuaWallOfflineFailure(Failure f) => f is ServerFailure && f.exception.type == ServerExceptionType.noInternet;

class DuaWallFeedState extends Equatable {
  const DuaWallFeedState({
    this.items = const [],
    this.index = 0,
    this.isLoading = true,
    this.isLoadingMore = false,
    this.hasMore = true,
    this.failed = false,
    this.isOffline = false,
    this.myStatus,
  });

  final List<DuaWallPostModel> items;

  /// Page currently on screen.
  final int index;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;

  /// First page failed for a non-network reason (error state).
  final bool failed;

  /// Network is down. With no items → offline state; with items → the wall
  /// stays readable and Ameens are queued until the connection is back.
  final bool isOffline;
  final DuaWallMyStatusModel? myStatus;

  bool get isEmpty => !isLoading && !failed && !isOffline && items.isEmpty && !hasMore;
  bool get isAtEnd => items.isNotEmpty && index >= items.length - 1 && !hasMore && !isLoadingMore;

  DuaWallFeedState copyWith({
    List<DuaWallPostModel>? items,
    int? index,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    bool? failed,
    bool? isOffline,
    DuaWallMyStatusModel? myStatus,
  }) => DuaWallFeedState(
    items: items ?? this.items,
    index: index ?? this.index,
    isLoading: isLoading ?? this.isLoading,
    isLoadingMore: isLoadingMore ?? this.isLoadingMore,
    hasMore: hasMore ?? this.hasMore,
    failed: failed ?? this.failed,
    isOffline: isOffline ?? this.isOffline,
    myStatus: myStatus ?? this.myStatus,
  );

  @override
  List<Object?> get props => [items, index, isLoading, isLoadingMore, hasMore, failed, isOffline, myStatus];
}

final duaWallFeedProvider = StateNotifierProvider.autoDispose<DuaWallFeedPresenter, DuaWallFeedState>((ref) {
  return DuaWallFeedPresenter(ref: ref, repo: ref.read(duaWallRepoProvider))..start();
});

/// The wall: one dua per screen, unseen first (server order), keyset paging,
/// seen-tracking batched to the server, optimistic Ameen with an offline queue.
class DuaWallFeedPresenter extends Presenter<DuaWallFeedState> {
  DuaWallFeedPresenter({required this.ref, required this.repo}) : super(const DuaWallFeedState());

  final Ref ref;
  final DuaWallRepo repo;

  static const _pageSize = 20;
  static const _prefetchDistance = 3;

  /// Fixed for the lifetime of the screen: duas seen during this session stay
  /// in the "unseen" segment, so paging never reorders or repeats.
  final DateTime _sessionStart = DateTime.now();

  final Set<String> _seenQueue = {};
  final Set<String> _sentSeen = {};
  final Set<String> _pendingAmeens = {};
  Timer? _seenTimer;
  StreamSubscription<InternetStatus>? _netSub;

  /// Dua the wall should open on (tapped on the dashboard). Used by the
  /// first successful load only.
  DuaWallPostModel? _initialDua;

  /// Opens the wall on [dua] instead of the first one. Call before the first
  /// page arrives (the page does it on its first build). Only stores the dua:
  /// safe to call while widgets build.
  void openOn(DuaWallPostModel? dua) => _initialDua ??= dua;

  List<String> get _languages {
    final app = ref.read(l10nProvider).localeName.split(RegExp('[_-]')).first.toLowerCase();
    final device = ui.PlatformDispatcher.instance.locales.map((l) => l.languageCode.toLowerCase());
    return {app, ...device}.toList();
  }

  void start() {
    ref.read(analyticsRepoProvider).trackFeatureOpen('dua_wall');
    _netSub = ref.read(internetProvider).onStatusChange.listen((status) {
      if (status == InternetStatus.connected) _onBackOnline();
    });
    unawaited(load());
    unawaited(refreshMyStatus());
  }

  Future<void> refreshMyStatus() async {
    final res = await repo.myStatus();
    if (!mounted) return;
    res.whenSuccess((s) => state = state.copyWith(myStatus: s));
  }

  /// First page (or full reload).
  Future<void> load() async {
    state = state.copyWith(isLoading: true, failed: false);
    final res = await repo.feed(languages: _languages, sessionStart: _sessionStart, limit: _pageSize);
    if (!mounted) return;
    res.when(
      (list) {
        final (items, index) = _placeInitialDua(list);
        state = DuaWallFeedState(
          items: items,
          index: index,
          isLoading: false,
          hasMore: list.length == _pageSize,
          myStatus: state.myStatus,
        );
      },
      (failure) {
        final offline = isDuaWallOfflineFailure(failure);
        state = state.copyWith(isLoading: false, failed: !offline, isOffline: offline);
      },
    );
    if (state.items.isNotEmpty) onPageChanged(state.index);
  }

  /// Where the wall opens: on the requested dua if it is in the first page
  /// (same server order as the dashboard, so the duas above it stay above),
  /// otherwise that dua is put first. Without a request: the first dua.
  (List<DuaWallPostModel>, int) _placeInitialDua(List<DuaWallPostModel> list) {
    final dua = _initialDua;
    if (dua == null) return (list, 0);
    _initialDua = null;
    final i = list.indexWhere((d) => d.id == dua.id);
    if (i >= 0) return (list, i);
    return ([dua, ...list], 0);
  }

  Future<void> loadMore() async {
    if (state.isLoading || state.isLoadingMore || !state.hasMore || state.items.isEmpty) return;
    state = state.copyWith(isLoadingMore: true);
    final res = await repo.feed(
      languages: _languages,
      sessionStart: _sessionStart,
      cursor: state.items.last.cursor,
      limit: _pageSize,
    );
    if (!mounted) return;
    res.when((list) {
      final known = {for (final d in state.items) d.id};
      state = state.copyWith(
        items: [...state.items, ...list.where((d) => !known.contains(d.id))],
        hasMore: list.length == _pageSize,
        isLoadingMore: false,
        isOffline: false,
      );
    }, (failure) => state = state.copyWith(isLoadingMore: false, isOffline: isDuaWallOfflineFailure(failure)));
  }

  void onPageChanged(int index) {
    if (index < 0 || index >= state.items.length) return;
    if (index != state.index) state = state.copyWith(index: index);
    final id = state.items[index].id;
    if (!_sentSeen.contains(id)) {
      _seenQueue.add(id);
      _seenTimer?.cancel();
      _seenTimer = Timer(const Duration(seconds: 2), _flushSeen);
      if (_seenQueue.length >= 10) unawaited(_flushSeen());
    }
    if (index >= state.items.length - _prefetchDistance) unawaited(loadMore());
  }

  Future<void> _flushSeen() async {
    _seenTimer?.cancel();
    if (_seenQueue.isEmpty) return;
    final batch = _seenQueue.toList();
    _seenQueue.clear();
    final res = await repo.markSeen(batch);
    res.when(
      (_) => _sentSeen.addAll(batch),
      (_) => _seenQueue.addAll(batch), // retried on the next flush / reconnect
    );
  }

  /// Optimistic: the count moves immediately. Offline → queued and sent when
  /// the connection is back ("ameens will update automatically").
  Future<void> sayAmeen(String id) async {
    final i = state.items.indexWhere((d) => d.id == id);
    if (i < 0 || state.items[i].hasAmeened) return;
    final before = state.items[i];
    _patch(id, before.copyWith(hasAmeened: true, ameenCount: before.ameenCount + 1));
    ref.read(analyticsRepoProvider).trackDuaWall(AnalyticsEvents.duaWallAmeen, {'offline': state.isOffline});

    final res = await repo.ameen(id);
    if (!mounted) return;
    res.when((count) => _patch(id, before.copyWith(hasAmeened: true, ameenCount: count)), (failure) {
      if (isDuaWallOfflineFailure(failure)) {
        _pendingAmeens.add(id);
        state = state.copyWith(isOffline: true);
        return;
      }
      _patch(id, before);
      ref.read(appEventProvider).send(ShowErrorEvent(failure));
    });
  }

  /// Report → the dua leaves this viewer's wall at once (the server also hides
  /// it from them; at 2 reports it leaves everyone's wall).
  Future<bool> report(String id, DuaWallReportReason reason, {String? details}) async {
    final res = await repo.report(id, reason, details: details);
    if (!mounted) return false;
    return res.when(
      (_) {
        ref.read(analyticsRepoProvider).trackDuaWall(AnalyticsEvents.duaWallReported, {'reason': reason.value});
        final items = [...state.items]..removeWhere((d) => d.id == id);
        state = state.copyWith(items: items, index: state.index.clamp(0, items.isEmpty ? 0 : items.length - 1));
        ref.read(appEventProvider).send(ShowSuccessMessageEvent(ref.read(l10nProvider).dua_wall_report_thanks));
        if (state.items.length - state.index <= _prefetchDistance) unawaited(loadMore());
        return true;
      },
      (failure) {
        ref.read(appEventProvider).send(ShowErrorEvent(failure));
        return false;
      },
    );
  }

  void markPostedToday() => state = state.copyWith(myStatus: DuaWallMyStatusModel(isPremium: true, postedToday: true));

  Future<void> _onBackOnline() async {
    if (!mounted) return;
    final wasOffline = state.isOffline;
    state = state.copyWith(isOffline: false);
    for (final id in _pendingAmeens.toList()) {
      final res = await repo.ameen(id);
      if (!mounted) return;
      res.whenSuccess((count) {
        _pendingAmeens.remove(id);
        final i = state.items.indexWhere((d) => d.id == id);
        if (i >= 0) _patch(id, state.items[i].copyWith(hasAmeened: true, ameenCount: count));
      });
    }
    unawaited(_flushSeen());
    if (state.items.isEmpty && (wasOffline || state.failed)) {
      await load();
    } else if (wasOffline) {
      unawaited(loadMore());
    }
  }

  void _patch(String id, DuaWallPostModel next) {
    state = state.copyWith(items: [for (final d in state.items) d.id == id ? next : d]);
  }

  @override
  void dispose() {
    _netSub?.cancel();
    _seenTimer?.cancel();
    if (_seenQueue.isNotEmpty) unawaited(repo.markSeen(_seenQueue.toList()));
    super.dispose();
  }
}
