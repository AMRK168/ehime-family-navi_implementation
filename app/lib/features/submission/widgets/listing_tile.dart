import 'package:flutter/material.dart';

import '../../../models/event.dart';
import '../../common/format/date_format.dart';
import '../listing_status.dart';

/// 掲載管理の1行(タイトル・期間・場所・掲載状態・編集ボタン)。
class ListingTile extends StatelessWidget {
  const ListingTile({super.key, required this.event, required this.onEdit});

  final Event event;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = listingStatusOf(event, DateTime.now());
    final active = status == ListingStatus.published;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: active
                          ? scheme.primaryContainer
                          : scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      status.label,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: active
                            ? scheme.onPrimaryContainer
                            : scheme.onSurface,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    formatEventPeriod(
                      event.startDate,
                      event.endDate,
                      startHasTime: event.startHasTime,
                      endHasTime: event.endHasTime,
                    ),
                    style: theme.textTheme.bodySmall,
                  ),
                  Text(
                    event.locationName ?? kNoValue,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: '編集',
              onPressed: onEdit,
            ),
          ],
        ),
      ),
    );
  }
}
