import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api/api_error.dart';
import '../../core/session/business_providers.dart';
import '../../core/session/session_providers.dart';
import '../../models/event.dart';
import '../../models/listing_request.dart';
import '../../repositories/repository_providers.dart';

/// 自分の事業者の掲載イベント(S-11)。ゲストが変わると取り直す。
/// `FORBIDDEN`(事業者でない)は画面側で [revokeBusiness] する。
final myListingsProvider = FutureProvider<List<Event>>((ref) async {
  ref.watch(currentUserIdProvider);
  return ref.watch(businessRepositoryProvider).myListings();
});

/// そのイベントについて運営へ送った連絡(新しい順)。連絡のシートを閉じたら破棄する。
final listingRequestsProvider = FutureProvider.autoDispose
    .family<List<ListingRequest>, String>((ref, eventId) async {
      ref.watch(currentUserIdProvider);
      return ref
          .watch(businessRepositoryProvider)
          .listRequests(eventId: eventId);
    });

/// 事業者の権限が無いときの案内。
const String kNotBusinessMessage = '事業者の権限がありません';

/// 掲載管理の API が `403 FORBIDDEN`(この端末は事業者でない)を返したか。
bool isNotBusiness(Object? error) =>
    error is ApiException && error.code == 'FORBIDDEN';

/// 権限を取り直して(事業者でなければ「掲載管理」タブが消える)、案内を出す。
/// await をまたいでも使えるよう、[container] と [messenger] は呼び出し側が先に取り出して渡す。
void revokeBusiness(
  ProviderContainer container,
  ScaffoldMessengerState messenger,
) {
  container.invalidate(isBusinessProvider);
  messenger.showSnackBar(const SnackBar(content: Text(kNotBusinessMessage)));
}
