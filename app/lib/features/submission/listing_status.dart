import '../../models/event.dart';

/// 掲載管理で見せる掲載の状態。
enum ListingStatus {
  published('掲載中'),
  expired('掲載期限切れ'),
  pending('確認待ち'),
  hidden('非掲載');

  const ListingStatus(this.label);
  final String label;
}

/// イベントの掲載状態を判定する。期限が過ぎていれば `expired` を優先する。
ListingStatus listingStatusOf(Event event, DateTime now) {
  final deadline = event.displayDeadline;
  // 期限日の終わり(翌日0時)を過ぎたら期限切れ。期限が無ければ終了日時で判断する。
  final DateTime? limit = deadline != null
      ? DateTime(deadline.year, deadline.month, deadline.day + 1)
      : (event.endDate ?? event.startDate)?.toLocal();
  if (limit != null && !now.isBefore(limit)) return ListingStatus.expired;
  return switch (event.submissionStatus) {
    'received' => ListingStatus.pending,
    'rejected' => ListingStatus.hidden,
    _ => ListingStatus.published,
  };
}
