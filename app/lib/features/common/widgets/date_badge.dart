import 'package:flutter/material.dart';

import '../format/date_format.dart';

/// 丸い日付バッジ(`11/3`)。日付がなければ `—`。
class DateBadge extends StatelessWidget {
  const DateBadge({super.key, required this.date, this.size = 52});

  final DateTime? date;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: scheme.primary, shape: BoxShape.circle),
      child: Text(
        formatMonthDay(date),
        style: TextStyle(
          color: scheme.onPrimary,
          fontSize: 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
