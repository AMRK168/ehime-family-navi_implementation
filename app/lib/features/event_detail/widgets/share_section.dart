import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/analytics/analytics_events.dart';
import '../../../core/analytics/analytics_service.dart';
import '../../../core/share/share_links.dart';
import '../../../models/event.dart';

/// イベントの共有。見ているイベントのページへのリンクを、LINEで送れる。
///
/// - 「LINEで共有」: LINEの共有画面を開く(スマホはLINEアプリ、PCはLINEのWeb共有)。
///   リンクは `{アプリのURL}/e/{eventId}`(プレビューにイベント名・日付・場所が出る)。開くとそのイベントの詳細が出る。
/// - 「リンクをコピー」: 同じリンクをクリップボードへ。
/// - 「家族に共有」トグルは、同じリンクのQRコードを出す。画面内の表示切替だけで、保存もサーバー送信もしない(既定ON)。
/// 共有の操作は `event_shared`(target = line / copy)として記録する。
class ShareSection extends ConsumerStatefulWidget {
  const ShareSection({super.key, required this.event, required this.via});

  final Event event;

  /// 詳細画面を開いた経由(AnalyticsVia)。
  final String via;

  static const double qrSize = 180;

  @override
  ConsumerState<ShareSection> createState() => _ShareSectionState();
}

class _ShareSectionState extends ConsumerState<ShareSection> {
  bool _showQr = true;

  Uri get _link => eventShareUri(widget.event.eventId);

  void _log(String target) {
    ref.read(analyticsProvider).log(AnalyticsEvents.eventShared, {
      AnalyticsKeys.eventId: widget.event.eventId,
      AnalyticsKeys.via: widget.via,
      AnalyticsKeys.target: target,
    });
  }

  void _shareToLine() {
    _log('line');
    final messenger = ScaffoldMessenger.of(context);
    // ブラウザのポップアップ制限に掛からないよう、クリック操作の中で直接開く。
    // Flutter Web では defaultTargetPlatform がブラウザの OS(iPhone / Android)を表す。
    final mobile =
        defaultTargetPlatform == TargetPlatform.iOS ||
        defaultTargetPlatform == TargetPlatform.android;
    launchUrl(
      lineShareUri(url: _link, text: shareTextOf(widget.event), mobile: mobile),
      mode: LaunchMode.externalApplication,
    ).then((opened) {
      if (!opened) {
        messenger.showSnackBar(
          const SnackBar(content: Text('LINEの共有画面を開けませんでした')),
        );
      }
    });
  }

  Future<void> _copy() async {
    _log('copy');
    final messenger = ScaffoldMessenger.of(context);
    await Clipboard.setData(ClipboardData(text: _link.toString()));
    messenger.showSnackBar(const SnackBar(content: Text('リンクをコピーしました')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
            child: Text('このイベントを共有', style: theme.textTheme.titleMedium),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: _shareToLine,
                  icon: const Icon(Icons.send_outlined),
                  label: const Text('LINEで共有'),
                ),
                OutlinedButton.icon(
                  onPressed: _copy,
                  icon: const Icon(Icons.link),
                  label: const Text('リンクをコピー'),
                ),
              ],
            ),
          ),
          if (isLocalOnlyHost(_link))
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text(
                '※開発中のURLです。このリンクは、このパソコンでしか開けません。',
                style: theme.textTheme.bodySmall,
              ),
            ),
          SwitchListTile(
            title: const Text('家族に共有'),
            subtitle: const Text('QRコードを家族に見せて、このイベントを共有できます'),
            secondary: const Icon(Icons.family_restroom_outlined),
            value: _showQr,
            onChanged: (v) => setState(() => _showQr = v),
          ),
          if (_showQr)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Center(
                child: Column(
                  children: [
                    // 読み取りやすさのため、QRはテーマに関係なく白地に黒で描く。
                    QrImageView(
                      data: _link.toString(),
                      size: ShareSection.qrSize,
                      padding: const EdgeInsets.all(12),
                      backgroundColor: Colors.white,
                    ),
                    const SizedBox(height: 4),
                    Text('共有用QRコード', style: theme.textTheme.bodySmall),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
