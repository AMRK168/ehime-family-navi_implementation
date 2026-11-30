import 'package:flutter/material.dart';

import '../../../models/reservation.dart';
import '../../common/format/date_format.dart';

/// 予約キャンセルの確認ダイアログ。「キャンセルする」で true を返す。
Future<bool> confirmCancelReservation(
  BuildContext context,
  Reservation reservation,
) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('予約をキャンセルしますか?'),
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
          child: const Text('キャンセルする'),
        ),
      ],
    ),
  );
  return result ?? false;
}
