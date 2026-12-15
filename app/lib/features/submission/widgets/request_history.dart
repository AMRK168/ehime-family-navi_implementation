import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../../models/listing_request.dart';
import '../../../models/price_band.dart';
import '../../common/format/date_format.dart';
import '../listings_providers.dart';

/// そのイベントについて運営へ送った連絡の履歴(状態・運営からのひとこと)。
class RequestHistory extends ConsumerWidget {
  const RequestHistory({super.key, required this.eventId});

  final String eventId;

  static const Map<String, String> _changeLabels = {
    'title': 'イベント名',
    'locationName': '場所',
    'description': '説明',
    'priceBand': '料金',
    'hoursNote': '時間の補足',
    'startDate': '開始日',
    'endDate': '終了日',
  };

  static String _summary(ListingRequest r) {
    final changes = r.changes;
    if (changes == null || changes.isEmpty) return r.message ?? '';
    return changes.entries
        .map((e) {
          final value = e.key == 'priceBand' && e.value is String
              ? PriceBand.labelOf(e.value as String)
              : '${e.value ?? '(空にする)'}';
          return '${_changeLabels[e.key] ?? e.key}: $value';
        })
        .join('\n');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final requests = ref.watch(listingRequestsProvider(eventId));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('送った連絡', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        requests.when(
          loading: () => const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          ),
          error: (e, _) => Row(
            children: [
              Expanded(
                child: Text(
                  ApiException.messageOf(e),
                  style: theme.textTheme.bodySmall,
                ),
              ),
              TextButton(
                onPressed: () =>
                    ref.invalidate(listingRequestsProvider(eventId)),
                child: const Text('再試行'),
              ),
            ],
          ),
          data: (items) => items.isEmpty
              ? Text('まだ送った連絡はありません', style: theme.textTheme.bodySmall)
              : Column(
                  children: [for (final r in items) _RequestCard(request: r)],
                ),
        ),
      ],
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request});

  final ListingRequest request;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final open = request.status == 'open';
    final note = request.operatorNote;
    final message = request.changes != null ? request.message : null;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  request.type == ListingRequestType.change ? '変更の申請' : '相談',
                  style: theme.textTheme.titleSmall,
                ),
                const SizedBox(width: 8),
                Text(
                  formatDateJa(request.createdAt),
                  style: theme.textTheme.bodySmall,
                ),
                const Spacer(),
                Chip(
                  label: Text(request.statusLabel),
                  visualDensity: VisualDensity.compact,
                  backgroundColor: open
                      ? scheme.tertiaryContainer
                      : scheme.surfaceContainerHighest,
                ),
              ],
            ),
            Text(RequestHistory._summary(request)),
            if (message != null && message.isNotEmpty)
              Text(message, style: theme.textTheme.bodySmall),
            if (note != null && note.isNotEmpty) ...[
              const SizedBox(height: 4),
              Text(
                '運営から: $note',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.primary,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
