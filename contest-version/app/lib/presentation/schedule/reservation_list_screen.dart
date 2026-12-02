import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/aws/api_client.dart';
import '../../data/providers/app_providers.dart';
import '../../data/providers/reservation_providers.dart';
import '../../domain/models/reservation.dart';

/// 予約一覧画面
///
/// 自分のアクティブな予約をリスト表示し、キャンセル操作を提供する。
class ReservationListScreen extends ConsumerWidget {
  const ReservationListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reservationsAsync = ref.watch(reservationsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('予約一覧'),
        centerTitle: true,
      ),
      body: reservationsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.red),
              const SizedBox(height: 12),
              Text('予約の取得に失敗しました', style: Theme.of(context).textTheme.bodyMedium),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => ref.invalidate(reservationsProvider),
                child: const Text('再試行'),
              ),
            ],
          ),
        ),
        data: (reservations) {
          if (reservations.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.event_available, size: 64, color: Colors.grey),
                  SizedBox(height: 12),
                  Text('予約はありません'),
                ],
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: reservations.length,
            itemBuilder: (context, index) {
              return _ReservationCard(reservation: reservations[index]);
            },
          );
        },
      ),
    );
  }
}

class _ReservationCard extends ConsumerWidget {
  final ReservationWithEvent reservation;

  const _ReservationCard({required this.reservation});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reservedDate = DateTime.tryParse(reservation.reservedDate);
    final dateLabel = reservedDate != null
        ? DateFormat('yyyy年M月d日（E）', 'ja').format(reservedDate)
        : reservation.reservedDate;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // イベントタイトル
            Text(
              reservation.eventTitle,
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 8),

            // カテゴリ + 住所
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    reservation.eventCategory,
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.blue.shade700,
                    ),
                  ),
                ),
                if (reservation.eventAddress != null) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      reservation.eventAddress!,
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey.shade600,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ],
            ),
            const SizedBox(height: 12),

            // 予約日
            Row(
              children: [
                Icon(Icons.calendar_today, size: 16, color: Colors.orange.shade700),
                const SizedBox(width: 6),
                Text(
                  '予約日: $dateLabel',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.orange.shade700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // キャンセルボタン
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => _confirmCancel(context, ref),
                icon: const Icon(Icons.cancel_outlined, size: 18),
                label: const Text('予約をキャンセル'),
                style: TextButton.styleFrom(foregroundColor: Colors.red),
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _confirmCancel(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('予約キャンセル'),
        content: Text('「${reservation.eventTitle}」の予約をキャンセルしますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('戻る'),
          ),
          FilledButton(
            onPressed: () async {
              Navigator.pop(context);
              await _cancelReservation(context, ref);
            },
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('キャンセルする'),
          ),
        ],
      ),
    );
  }

  Future<void> _cancelReservation(BuildContext context, WidgetRef ref) async {
    final service = ref.read(reservationServiceProvider);
    try {
      await service.cancelReservation(reservation.reservationId);

      // ローカルキャッシュ更新
      ref.read(reservedEventIdsProvider.notifier).removeEventId(reservation.eventId);

      // 予約一覧を再取得
      ref.invalidate(reservationsProvider);

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('予約をキャンセルしました')),
        );
      }
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('キャンセルに失敗しました: ${e.message}'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }
  }
}
