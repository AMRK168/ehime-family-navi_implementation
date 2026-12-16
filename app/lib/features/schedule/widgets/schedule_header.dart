import 'package:flutter/material.dart';

import '../../../app/router.dart';
import '../reservation_list_screen.dart';

/// スケジュール上部の見出しと「予定の一覧」への導線。
class ScheduleHeader extends StatelessWidget {
  const ScheduleHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'スケジュール',
              style: Theme.of(context).textTheme.headlineSmall,
            ),
          ),
          TextButton.icon(
            onPressed: () =>
                AppRouter.push(context, const ReservationListScreen()),
            icon: const Icon(Icons.list_alt),
            label: const Text('予定の一覧'),
          ),
        ],
      ),
    );
  }
}
