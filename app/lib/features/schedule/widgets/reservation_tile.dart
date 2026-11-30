import 'package:flutter/material.dart';

import '../../../models/reservation.dart';
import '../../common/format/date_format.dart';
import '../../common/widgets/date_badge.dart';

/// 予約1件の行。スケジュール(タップで詳細)と予約一覧(キャンセルつき)で共用する。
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

  /// 指定するとキャンセルボタンを出す。
  final VoidCallback? onCancel;

  /// キャンセル処理中はボタンを無効にする。
  final bool cancelling;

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
                  ],
                ),
              ),
              if (onCancel != null)
                TextButton(
                  onPressed: cancelling ? null : onCancel,
                  child: const Text('キャンセル'),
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
