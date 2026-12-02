import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../data/aws/api_client.dart';
import '../../data/providers/app_providers.dart';
import '../../data/providers/reservation_providers.dart';

/// イベント予約用BottomSheet
///
/// イベント詳細画面から呼び出し、DatePickerで参加予定日を選択→POST /reservations実行。
/// 成功時: SnackBar「予約しました」+ reservedEventIdsProvider更新
/// 409時: SnackBar「この日は既に予約済みです」
class ReservationSheet extends ConsumerStatefulWidget {
  final String eventId;
  final String eventTitle;
  /// イベントの掲載期限（DatePickerのlastDateに使用）
  final DateTime displayDeadline;

  const ReservationSheet({
    super.key,
    required this.eventId,
    required this.eventTitle,
    required this.displayDeadline,
  });

  @override
  ConsumerState<ReservationSheet> createState() => _ReservationSheetState();
}

class _ReservationSheetState extends ConsumerState<ReservationSheet> {
  DateTime? _selectedDate;
  bool _isSubmitting = false;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 24,
        right: 24,
        top: 24,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // タイトル
          Text(
            'イベントを予約',
            style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Text(
            widget.eventTitle,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Colors.grey.shade600,
                ),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          const SizedBox(height: 24),

          // 日付選択ボタン
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _isSubmitting ? null : _selectDate,
              icon: const Icon(Icons.calendar_today),
              label: Text(
                _selectedDate != null
                    ? DateFormat('yyyy年M月d日（E）', 'ja').format(_selectedDate!)
                    : '参加予定日を選択',
              ),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 24),

          // 予約ボタン
          SizedBox(
            width: double.infinity,
            height: 48,
            child: FilledButton(
              onPressed:
                  (_selectedDate != null && !_isSubmitting) ? _submit : null,
              child: _isSubmitting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('予約する'),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _selectDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate ?? now,
      firstDate: now,
      // 掲載期限までしか選択できないようにする
      lastDate: widget.displayDeadline,
      locale: const Locale('ja'),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _submit() async {
    if (_selectedDate == null) return;

    setState(() => _isSubmitting = true);

    final reservedDate = DateFormat('yyyy-MM-dd').format(_selectedDate!);
    final service = ref.read(reservationServiceProvider);

    try {
      await service.createReservation(
        eventId: widget.eventId,
        reservedDate: reservedDate,
      );

      // ローカルキャッシュ更新
      ref.read(reservedEventIdsProvider.notifier).addEventId(widget.eventId);

      // 予約一覧を再取得
      ref.invalidate(reservationsProvider);

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('予約しました')),
        );
      }
    } on ApiException catch (e) {
      setState(() => _isSubmitting = false);
      if (!mounted) return;

      final msg = switch (e.errorCode) {
        'DUPLICATE' => 'この日は既に予約済みです',
        'NOT_FOUND' => 'イベントが見つかりません',
        _ => 'エラーが発生しました: ${e.message}',
      };
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );
    }
  }
}

/// 予約作成用BottomSheetを表示するヘルパー関数
///
/// [displayDeadline] イベントの掲載期限。DatePickerの最終選択可能日に使用。
void showReservationSheet(
  BuildContext context, {
  required String eventId,
  required String eventTitle,
  required DateTime displayDeadline,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
    ),
    builder: (_) => ReservationSheet(
      eventId: eventId,
      eventTitle: eventTitle,
      displayDeadline: displayDeadline,
    ),
  );
}
