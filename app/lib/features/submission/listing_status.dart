import '../../core/util/open_days.dart';
import '../../models/event.dart';

/// 掲載管理で見せる掲載の状態。
enum ListingStatus {
  published('掲載中'),
  ended('掲載終了'),
  withdrawn('取り下げ');

  const ListingStatus(this.label);
  final String label;
}

/// 終了の何日前から「あと◯日で掲載が終わります」と「再申請」を出すか(business_listing_spec_v2.md 7章)。
const int kExpiryNoticeDays = 14;

/// 掲載の状態。取り下げ > 掲載期間切れ(`expired`)・開催期間の終了 > 掲載中 の順に判定する。
ListingStatus listingStatusOf(Event event, DateTime now) {
  if (event.isWithdrawn) return ListingStatus.withdrawn;
  if (event.expired) return ListingStatus.ended;
  final today = dayOf(now);
  final expires = event.expiresAt;
  if (expires != null && today.isAfter(dayOf(expires))) {
    return ListingStatus.ended;
  }
  final span = eventSpanOf(event);
  if (span != null && today.isAfter(span.end)) return ListingStatus.ended;
  return ListingStatus.published;
}

/// 掲載の最終日(`expiresAt`)までの残り日数。今日が最終日なら0。`expiresAt` が無ければ null。
int? daysLeftOf(Event event, DateTime now) {
  final expires = event.expiresAt;
  if (expires == null) return null;
  final e = dayOf(expires);
  final t = dayOf(now);
  // 夏時間の影響を受けないよう UTC の日付どうしで数える。
  return DateTime.utc(e.year, e.month, e.day)
      .difference(DateTime.utc(t.year, t.month, t.day))
      .inDays;
}

/// 「あと◯日で掲載が終わります」。掲載中で、残りが [kExpiryNoticeDays] 日以内のときだけ。
String? expiryNoticeOf(Event event, DateTime now) {
  if (listingStatusOf(event, now) != ListingStatus.published) return null;
  final days = daysLeftOf(event, now);
  if (days == null || days < 0 || days > kExpiryNoticeDays) return null;
  return days == 0 ? '今日で掲載が終わります' : 'あと$days日で掲載が終わります';
}

/// 「再申請」を出すか: 終わった・取り下げた掲載、または残りが [kExpiryNoticeDays] 日以内。
bool canResubmit(Event event, DateTime now) {
  if (listingStatusOf(event, now) != ListingStatus.published) return true;
  final days = daysLeftOf(event, now);
  return days != null && days <= kExpiryNoticeDays;
}
