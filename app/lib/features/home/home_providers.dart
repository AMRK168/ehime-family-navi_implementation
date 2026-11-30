import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/session/session_providers.dart';
import '../../models/event.dart';
import '../../repositories/repository_providers.dart';

/// ホームの「オススメ新着」に出す件数。
const int kHomeRecommendLimit = 10;

/// S-01 のオススメ新着(`GET /events/recommend`)。
/// ゲストが再発行されたら取り直す。プル更新は `ref.invalidate` で行う。
final homeRecommendProvider = FutureProvider<List<Event>>((ref) {
  ref.watch(currentUserIdProvider);
  return ref
      .watch(eventRepositoryProvider)
      .recommend(limit: kHomeRecommendLimit);
});
