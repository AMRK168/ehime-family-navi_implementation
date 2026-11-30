import 'package:flutter/material.dart';

import '../../../models/event.dart';
import '../../common/widgets/ai_collected_badge.dart';
import '../../common/format/category_labels.dart';

/// 詳細の先頭: 画像、タイトル、カテゴリ、AI収集バッジ。画像が無い/読めないときは代替表示。
class EventHeader extends StatelessWidget {
  const EventHeader({super.key, required this.event});

  final Event event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final category = event.category;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: _EventImage(url: event.imageUrl),
          ),
        ),
        const SizedBox(height: 16),
        Text(event.title, style: theme.textTheme.headlineSmall),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 4,
          children: [
            if (category != null && category.isNotEmpty)
              Chip(label: Text(categoryLabelOf(category))),
            if (event.isAiCollected) const AiCollectedBadge(),
          ],
        ),
      ],
    );
  }
}

class _EventImage extends StatelessWidget {
  const _EventImage({required this.url});

  final String? url;

  Widget _placeholder(BuildContext context, {bool loading = false}) {
    final scheme = Theme.of(context).colorScheme;
    return ColoredBox(
      color: scheme.primaryContainer,
      child: Center(
        child: loading
            ? const CircularProgressIndicator()
            : Icon(Icons.image_outlined, size: 48, color: scheme.outline),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final u = url;
    if (u == null || u.isEmpty) return _placeholder(context);
    return Image.network(
      u,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stack) => _placeholder(context),
      loadingBuilder: (context, child, progress) =>
          progress == null ? child : _placeholder(context, loading: true),
    );
  }
}
