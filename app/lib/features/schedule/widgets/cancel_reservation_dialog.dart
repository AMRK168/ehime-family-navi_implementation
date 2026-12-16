import 'package:flutter/material.dart';

import '../../../models/reservation.dart';
import '../../common/format/date_format.dart';

/// 予定から外す確認ダイアログ。「外す」で true を返す。
Future<bool> confirmCancelReservation(
  BuildContext context,
  Reservation reservation,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('予定から外しますか?'),
      content: Text(
        '${reservation.eventTitle}\n${formatDateJa(reservation.reservedDate)}',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: const Text('戻る'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(true),
          child: const Text('外す'),
        ),
      ],
    ),
  );
  return result ?? false;
}
