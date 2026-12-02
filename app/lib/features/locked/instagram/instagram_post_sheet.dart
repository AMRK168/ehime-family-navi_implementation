import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import 'caption_editor.dart';
import 'event_picker.dart';
import 'instagram_caption.dart';
import 'instagram_launcher.dart';
import 'instagram_post_providers.dart';

/// LocaLens(準備中)から Instagram へ投稿するための下から出る画面。
///
/// 1. 投稿に載せるイベントを選ぶ(任意。予約中・行ってきたイベントが最上位)
/// 2. 投稿文を確認・編集する(書き出し「行ってきた / 行く予定 / 行ってみたい」と、説明を入れるか)
/// 3. 「文章をコピーしてInstagramを開く」: 投稿文をクリップボードに入れ、Instagram の新規投稿画面を開く
///
/// 押したときに `alt_app_launch`(target = instagram、withEvent、postKind、eventId)を記録する。
Future<void> showInstagramPostSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const FractionallySizedBox(
      heightFactor: 0.9,
      child: InstagramPostSheet(),
    ),
  );
}

class InstagramPostSheet extends ConsumerStatefulWidget {
  const InstagramPostSheet({super.key});

  /// 開いたあとに出す案内。
  static const String copiedMessage = '投稿文をコピーしました。Instagramの投稿の説明欄に貼り付けてください';

  @override
  ConsumerState<InstagramPostSheet> createState() => _InstagramPostSheetState();
}

class _InstagramPostSheetState extends ConsumerState<InstagramPostSheet> {
  PostCandidate? _selected;

  void _launch({
    required String caption,
    PostCandidate? candidate,
    PostKind? kind,
  }) {
    ref.read(analyticsProvider).log(AnalyticsEvents.altAppLaunch, {
      AnalyticsKeys.target: 'instagram',
      AnalyticsKeys.withEvent: candidate != null,
      if (candidate != null) AnalyticsKeys.eventId: candidate.event.eventId,
      if (kind != null) AnalyticsKeys.postKind: kind.name,
    });
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    // ブラウザは「押した操作の中」でないとコピーや別アプリの起動を許さないことがあるため、待たずに続けて呼ぶ。
    Clipboard.setData(ClipboardData(text: caption));
    final opening = openInstagramComposer();
    navigator.pop();
    opening.then((opened) {
      messenger.showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(
            opened
                ? InstagramPostSheet.copiedMessage
                : 'Instagramを開けませんでした。投稿文はコピーしてあります',
          ),
          action: SnackBarAction(label: '開かない場合', onPressed: openInstagramWeb),
        ),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final selected = _selected;
    if (selected != null) {
      return CaptionEditor(
        candidate: selected,
        onBack: () => setState(() => _selected = null),
        onSubmit: (caption, kind) =>
            _launch(caption: caption, candidate: selected, kind: kind),
      );
    }
    return EventPicker(
      candidates: ref.watch(instagramCandidatesProvider),
      onRetry: () => ref.invalidate(instagramCandidatesProvider),
      onSelect: (c) => setState(() => _selected = c),
      onSkip: () => _launch(caption: captionWithoutEvent()),
    );
  }
}
