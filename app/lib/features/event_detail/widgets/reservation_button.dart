import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import '../event_detail_providers.dart';
import '../reservation_sheet.dart';
import '../reservation_window.dart';

/// 「予約する」ボタンと、予約できない理由・予約済みの日付の表示。
class ReservationButton extends ConsumerWidget {
  const ReservationButton({super.key, required this.event, required this.via});

  final Event event;
  final String via;

  Future<void> _reserve(BuildContext context, ReservationWindow window) async {
    final messenger = ScaffoldMessenger.of(context);
    final reserved = await showReservationSheet(
      context,
      event: event,
      via: via,
      window: window,
    );
    if (reserved == true) {
      messenger.showSnackBar(
        const SnackBar(content: Text('予約しました。スケジュールに追加されました')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final window = ReservationWindow.of(event, DateTime.now());
    final reservations =
        ref.watch(eventReservationsProvider(event.eventId)).valueOrNull ??
        const [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: window.isAvailable
              ? () => _reserve(context, window)
              : null,
          icon: const Icon(Icons.event_available_outlined),
          label: const Text('予約する'),
        ),
        if (!window.isAvailable)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              window.unavailableReason!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
        for (final r in reservations)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              '予約済み(${formatDateJa(r.reservedDate)})',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
      ],
    );
  }
}
