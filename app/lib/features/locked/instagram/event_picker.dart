import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error.dart';
import '../../common/format/date_format.dart';
import '../../common/widgets/date_badge.dart';
import 'instagram_post_providers.dart';

/// 投稿に載せるイベントを選ぶ一覧。予定に入れた・行ってきたイベントを先に、その後に開催中・近日のイベント。
/// 上部の欄でイベント名・場所をしぼりこめる。イベントを載せずに開くこともできる。
class EventPicker extends StatefulWidget {
  const EventPicker({
    super.key,
    required this.candidates,
    required this.onRetry,
    required this.onSelect,
    required this.onSkip,
  });

  final AsyncValue<List<PostCandidate>> candidates;
  final VoidCallback onRetry;
  final ValueChanged<PostCandidate> onSelect;
  final VoidCallback onSkip;

  @override
  State<EventPicker> createState() => _EventPickerState();
}

class _EventPickerState extends State<EventPicker> {
  String _filter = '';

  bool _matches(PostCandidate c) {
    final q = _filter.trim().toLowerCase();
    if (q.isEmpty) return true;
    final text = '${c.event.title} ${c.event.locationName ?? ''}'.toLowerCase();
    return q.split(RegExp(r'\s+')).every(text.contains);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text('Instagramに投稿する', style: theme.textTheme.titleLarge),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Text(
            '投稿に載せるイベントを選んでください(任意)。イベント名・日時・場所の入った投稿文を用意します。',
            style: theme.textTheme.bodySmall,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
          child: OutlinedButton.icon(
            onPressed: widget.onSkip,
            icon: const Icon(Icons.open_in_new),
            label: const Text('イベントを載せずにInstagramを開く'),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          child: TextField(
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'イベント名・場所でしぼりこむ',
              isDense: true,
            ),
            onChanged: (v) => setState(() => _filter = v),
          ),
        ),
        Expanded(
          child: widget.candidates.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => _Error(
              message: e is ApiException ? e.message : 'イベントを読み込めませんでした',
              onRetry: widget.onRetry,
            ),
            data: (all) => _List(
              related: all.where((c) => c.related && _matches(c)).toList(),
              others: all.where((c) => !c.related && _matches(c)).toList(),
              onSelect: widget.onSelect,
            ),
          ),
        ),
      ],
    );
  }
}

class _List extends StatelessWidget {
  const _List({
    required this.related,
    required this.others,
    required this.onSelect,
  });

  final List<PostCandidate> related;
  final List<PostCandidate> others;
  final ValueChanged<PostCandidate> onSelect;

  @override
  Widget build(BuildContext context) {
    if (related.isEmpty && others.isEmpty) {
      return const Center(child: Text('該当するイベントがありません'));
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (related.isNotEmpty) ...[
          const _Header('予定・行ってきたイベント'),
          for (final c in related)
            _Tile(candidate: c, onTap: () => onSelect(c)),
        ],
        if (others.isNotEmpty) ...[
          const _Header('そのほかのイベント(開催中・近日)'),
          for (final c in others) _Tile(candidate: c, onTap: () => onSelect(c)),
        ],
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.primary,
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({required this.candidate, required this.onTap});

  final PostCandidate candidate;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final e = candidate.event;
    // 開催中の長期イベントは開始日だと終わったように見えるため、日付バッジと同じく「開催中〜終了日」にする。
    final when = e.startDate == null
        ? ''
        : DateBadge.isOngoing(e.startDate, e.endDate, DateTime.now())
        ? '開催中〜${formatMonthDay(e.endDate)}'
        : formatMonthDay(e.startDate);
    final place = e.locationName?.trim() ?? '';
    final subtitle = [when, place].where((s) => s.isNotEmpty).join(' ・ ');
    return ListTile(
      title: Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: candidate.related
          ? Chip(
              label: Text(candidate.kind.label),
              visualDensity: VisualDensity.compact,
            )
          : const Icon(Icons.chevron_right),
      onTap: onTap,
    );
  }
}

class _Error extends StatelessWidget {
  const _Error({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 8),
          TextButton(onPressed: onRetry, child: const Text('再試行')),
        ],
      ),
    );
  }
}
