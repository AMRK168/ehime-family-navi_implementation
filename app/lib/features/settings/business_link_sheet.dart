import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/session/business_providers.dart';
import '../../repositories/repository_providers.dart';

/// 入力を正規化する(前後の空白を除き、大文字にする)。
String normalizeLinkCode(String raw) => raw.trim().toUpperCase();

final RegExp _codePattern = RegExp(r'^LINK(-[A-Z0-9]+)+$');

/// `LINK-XXXX-XXXX` 形式かをゆるく確認する(桁数は見ない。最終判断はサーバー)。
bool looksLikeLinkCode(String normalized) => _codePattern.hasMatch(normalized);

/// 事業者の引き継ぎシート(設定 S-14)。運営が発行した1回限りの引き継ぎコードを入力すると、
/// この端末が事業者のメンバーになり、「掲載管理」タブが出る。
class BusinessLinkSheet extends ConsumerStatefulWidget {
  const BusinessLinkSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const BusinessLinkSheet(),
    );
  }

  @override
  ConsumerState<BusinessLinkSheet> createState() => _BusinessLinkSheetState();
}

class _BusinessLinkSheetState extends ConsumerState<BusinessLinkSheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _redeem() async {
    if (_busy) return;
    final code = normalizeLinkCode(_controller.text);
    if (!looksLikeLinkCode(code)) {
      setState(() => _error = 'コードの形式を確認してください(例: LINK-XXXX-XXXX)');
      return;
    }
    // await をまたいで使うものは先に取り出す(シートが閉じられても処理を完了できるように)。
    final container = ProviderScope.containerOf(context);
    final repository = ref.read(businessRepositoryProvider);
    final analytics = ref.read(analyticsProvider);
    final tab = ref.read(selectedTabProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await repository.redeem(code);
    } on ApiException catch (e) {
      _fail(e.code == 'NOT_FOUND' ? 'コードが見つからないか、期限が切れています' : e.message);
      return;
    }
    // 権限を取り直してから(掲載管理タブが出てから)タブを移す。
    container.invalidate(isBusinessProvider);
    await container.read(isBusinessProvider.future);
    analytics.log(AnalyticsEvents.businessLinked);
    tab.select(MainTab.listings);
    messenger.showSnackBar(const SnackBar(content: Text('掲載管理が使えるようになりました')));
    if (mounted) navigator.pop();
  }

  void _fail(String message) {
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(
        24,
        8,
        24,
        24 + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('事業者の引き継ぎ', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text(
            '別の端末やブラウザで掲載管理を使うときに、運営が発行した引き継ぎコードを入力してください。コードは1回だけ使えます。',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            enabled: !_busy,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _redeem(),
            decoration: InputDecoration(
              labelText: '引き継ぎコード',
              hintText: 'LINK-XXXX-XXXX',
              errorText: _error,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _redeem,
            child: _busy
                ? SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: theme.colorScheme.onPrimary,
                    ),
                  )
                : const Text('登録'),
          ),
        ],
      ),
    );
  }
}
