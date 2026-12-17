import 'package:flutter/material.dart';

import '../../../models/reservation.dart';
import '../../common/format/date_format.dart';
import '../../common/widgets/date_badge.dart';

/// 予約1件の行。スケジュール(タップで詳細)と予定の一覧(「予定から外す」つき)で共用する。
///
/// `Reservation` に場所の項目は無いので、タイトルと予約日だけを表示する。
class ReservationTile extends StatelessWidget {
  const ReservationTile({
    super.key,
    required this.reservation,
    this.onTap,
    this.onCancel,
    this.cancelling = false,
  });

  final Reservation reservation;
  final VoidCallback? onTap;

  /// 指定すると「予定から外す」ボタンを出す。
  final VoidCallback? onCancel;

  /// 外す処理中はボタンを無効にする。
  final bool cancelling;

  /// 予約の後に主催者がその日をお休みにした(または掲載を取り下げた)ときの案内。
  static const String dayClosedMessage = 'この日はお休みになりました。主催者にご確認ください';

  /// 出典で中止・延期が分かったとき。
  static const String cancelledMessage = 'このイベントは中止(または延期)になりました';

  /// 掲載が終わった(取り下げ・出典から消えたなど)とき。
  static const String endedMessage = 'このイベントの掲載は終わりました。主催者にご確認ください';

  /// 予定に出す注意。中止・掲載の終了を、お休みより先に出す。無ければ null。
  String? get notice => switch (reservation.eventNotice) {
    'cancelled' => cancelledMessage,
    'ended' => endedMessage,
    _ => reservation.dayClosed ? dayClosedMessage : null,
  };

  @override
  Widget build(BuildContext context) {
    final title = reservation.eventTitle.isEmpty
        ? kNoValue
        : reservation.eventTitle;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              DateBadge(date: reservation.reservedDate),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      formatDateJa(reservation.reservedDate),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (notice case final message?) ...[
                      const SizedBox(height: 4),
                      Text(
                        message,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.error,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (onCancel != null)
                TextButton(
                  onPressed: cancelling ? null : onCancel,
                  child: const Text('予定から外す'),
                )
              else
                const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}
