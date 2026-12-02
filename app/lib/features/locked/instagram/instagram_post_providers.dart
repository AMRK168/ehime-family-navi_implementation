import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../core/session/session_providers.dart';
import '../../../models/event.dart';
import '../../../models/reservation.dart';
import '../../../models/visit.dart';
import '../../../repositories/repository_providers.dart';
import 'instagram_caption.dart';

/// 投稿に載せるイベントの候補と、その人との関係(行ってきた / 予約中 / 関係なし)。
@immutable
class PostCandidate {
  const PostCandidate({
    required this.event,
    required this.kind,
    this.related = false,
    this.actedAt,
  });

  final Event event;

  /// 既定の投稿の種類(行ってきた → visited、予約中 → planned、それ以外 → wish)。
  final PostKind kind;

  /// 予約したか「行ってきた」を押したイベントか(選択肢の最上位に出す)。
  final bool related;

  /// 予約・来訪を記録した日時(新しい順に並べる)。
  final DateTime? actedAt;
}

/// 「そのほかのイベント」として読む件数(開催中・近日のもの)。
const int kOtherCandidatesLimit = 50;

/// 失敗しても止めずに null を返す(取れた分だけで一覧を作るため)。
Future<T?> _orNull<T>(Future<T> future, List<ApiException> errors) async {
  try {
    return await future;
  } on ApiException catch (e) {
    errors.add(e);
    return null;
  }
}

/// 選択肢の一覧。予約中・行ってきたイベント(記録の新しい順)を先に、その後に開催中・近日のイベント。
///
/// 行ってきたイベントは終わっていることが多いので、一覧に無ければ1件ずつ詳細を取る。
/// 一部の取得に失敗しても、取れた分だけで一覧を出す(3つとも失敗したらエラー)。
final instagramCandidatesProvider =
    FutureProvider.autoDispose<List<PostCandidate>>((ref) async {
      ref.watch(currentUserIdProvider);
      final events = ref.watch(eventRepositoryProvider);
      final errors = <ApiException>[];
      final upcomingF = _orNull(
        events.search(limit: kOtherCandidatesLimit),
        errors,
      );
      final reservationsF = _orNull<List<Reservation>>(
        ref.watch(reservationRepositoryProvider).list(),
        errors,
      );
      final visitsF = _orNull<List<Visit>>(
        ref.watch(visitRepositoryProvider).list(),
        errors,
      );
      final upcoming = (await upcomingF)?.items ?? const <Event>[];
      final reservations = await reservationsF;
      final visits = await visitsF;
      if (errors.length == 3) throw errors.first;

      // eventId → (種類, 日時)。行ってきたは予約より優先する。
      final relation = <String, (PostKind, DateTime?)>{};
      for (final r in reservations ?? const <Reservation>[]) {
        if (!r.isActive) continue;
        relation[r.eventId] = (PostKind.planned, r.createdAt ?? r.reservedDate);
      }
      for (final v in visits ?? const <Visit>[]) {
        relation[v.eventId] = (PostKind.visited, v.visitedAt);
      }

      final byId = {for (final e in upcoming) e.eventId: e};
      final missing = [
        for (final id in relation.keys)
          if (!byId.containsKey(id)) id,
      ];
      final fetched = await Future.wait(
        missing.map((id) => _orNull(events.getById(id), errors)),
      );
      for (final e in fetched.whereType<Event>()) {
        byId[e.eventId] = e;
      }

      final related =
          [
            for (final MapEntry(key: id, value: (kind, at)) in relation.entries)
              if (byId[id] case final Event e)
                PostCandidate(event: e, kind: kind, related: true, actedAt: at),
          ]..sort(
            (a, b) =>
                (b.actedAt ?? DateTime(0)).compareTo(a.actedAt ?? DateTime(0)),
          );
      final others = [
        for (final e in upcoming)
          if (!relation.containsKey(e.eventId))
            PostCandidate(event: e, kind: PostKind.wish),
      ];
      return [...related, ...others];
    });
