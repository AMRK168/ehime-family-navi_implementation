import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import 'widgets/external_launcher.dart';

/// 詳細画面から主催者へ連絡する操作(電話・ホームページ)。
/// 押したら `organizer_contact`(eventId / method / via)を記録する。電話番号・URL はログに入れない。
abstract final class OrganizerContact {
  static const String methodPhone = 'phone';
  static const String methodWebsite = 'website';

  /// 電話をかけられないときのダイアログの見出し。
  static const String callDialogTitle = '電話をかける';

  static void _log(WidgetRef ref, String eventId, String method, String via) {
    ref.read(analyticsProvider).log(AnalyticsEvents.organizerContact, {
      AnalyticsKeys.eventId: eventId,
      AnalyticsKeys.method: method,
      AnalyticsKeys.via: via,
    });
  }

  /// 電話アプリで発信画面を開く。開けなければ番号とコピーのダイアログを出す。
  /// パソコンのブラウザは `tel:` を開けたかどうか分からない(常に成功と返る)ため、スマホ以外は最初からダイアログを出す。
  static Future<void> call(
    BuildContext context,
    WidgetRef ref, {
    required String eventId,
    required String phone,
    required String via,
  }) async {
    _log(ref, eventId, methodPhone, via);
    if (ExternalLauncher.isMobileDevice && await ExternalLauncher.dial(phone)) {
      return;
    }
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => _CallDialog(phone: phone),
    );
  }

  /// ホームページを外部ブラウザで開く。開けなければ SnackBar を出す。
  static Future<void> openWebsite(
    BuildContext context,
    WidgetRef ref, {
    required String eventId,
    required String url,
    required String via,
  }) async {
    _log(ref, eventId, methodWebsite, via);
    final messenger = ScaffoldMessenger.of(context);
    if (!await ExternalLauncher.openUrl(url)) {
      messenger.showSnackBar(const SnackBar(content: Text('ホームページを開けませんでした')));
    }
  }
}

/// 電話アプリを開けないとき(パソコンなど)の、番号の表示とコピー。
class _CallDialog extends StatelessWidget {
  const _CallDialog({required this.phone});

  final String phone;

  Future<void> _copy(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await Clipboard.setData(ClipboardData(text: phone));
    navigator.pop();
    messenger.showSnackBar(const SnackBar(content: Text('電話番号をコピーしました')));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AlertDialog(
      title: const Text(OrganizerContact.callDialogTitle),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('この番号にお電話ください', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 8),
          SelectableText(phone, style: theme.textTheme.headlineSmall),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('閉じる'),
        ),
        FilledButton.icon(
          onPressed: () => _copy(context),
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('番号をコピー'),
        ),
      ],
    );
  }
}
