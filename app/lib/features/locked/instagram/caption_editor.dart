import 'package:flutter/material.dart';

import 'instagram_caption.dart';
import 'instagram_post_providers.dart';

/// 選んだイベントの投稿文を確認・編集する。
/// 書き出し(行ってきた / 行く予定 / 行ってみたい)と「説明を入れる」を変えると文章を作り直す。手で直した文章もそのまま送れる。
class CaptionEditor extends StatefulWidget {
  const CaptionEditor({
    super.key,
    required this.candidate,
    required this.onBack,
    required this.onSubmit,
  });

  final PostCandidate candidate;
  final VoidCallback onBack;
  final void Function(String caption, PostKind kind) onSubmit;

  /// Instagram に投稿文を直接入れられない理由の案内。
  static const String pasteNote =
      'Instagramは他のアプリから投稿文を入れられないため、この文章をコピーしてから開きます。'
      '投稿の説明欄を長押しして「ペースト」してください。';

  @override
  State<CaptionEditor> createState() => _CaptionEditorState();
}

class _CaptionEditorState extends State<CaptionEditor> {
  late PostKind _kind = widget.candidate.kind;
  bool _includeDescription = true;
  late final TextEditingController _text = TextEditingController(
    text: _build(),
  );

  bool get _hasDescription =>
      (widget.candidate.event.description?.trim() ?? '').isNotEmpty;

  String _build() => buildCaption(
    widget.candidate.event,
    kind: _kind,
    includeDescription: _includeDescription,
  );

  void _rebuild() => _text.text = _build();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Row(
          children: [
            IconButton(
              onPressed: widget.onBack,
              icon: const Icon(Icons.arrow_back),
              tooltip: 'イベントを選び直す',
            ),
            Expanded(child: Text('投稿文を確認', style: theme.textTheme.titleLarge)),
          ],
        ),
        const SizedBox(height: 4),
        Text(widget.candidate.event.title, style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          children: [
            for (final k in PostKind.values)
              ChoiceChip(
                label: Text(k.label),
                selected: _kind == k,
                onSelected: (_) => setState(() {
                  _kind = k;
                  _rebuild();
                }),
              ),
          ],
        ),
        if (_hasDescription)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('イベントの説明を入れる'),
            value: _includeDescription,
            onChanged: (v) => setState(() {
              _includeDescription = v;
              _rebuild();
            }),
          ),
        const SizedBox(height: 8),
        TextField(
          controller: _text,
          minLines: 6,
          maxLines: 14,
          decoration: const InputDecoration(
            labelText: '投稿文(自由に書き換えられます)',
            border: OutlineInputBorder(),
            alignLabelWithHint: true,
          ),
        ),
        const SizedBox(height: 12),
        Text(CaptionEditor.pasteNote, style: theme.textTheme.bodySmall),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: () => widget.onSubmit(_text.text, _kind),
          icon: const Icon(Icons.content_copy),
          label: const Text('文章をコピーしてInstagramを開く'),
        ),
      ],
    );
  }
}
