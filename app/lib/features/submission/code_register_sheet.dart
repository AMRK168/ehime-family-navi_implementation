import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/main_navigation_providers.dart';
import '../../core/analytics/analytics_events.dart';
import '../../core/analytics/analytics_service.dart';
import '../../core/api/api_error.dart';
import '../../core/storage/prefs_providers.dart';
import '../../repositories/repository_providers.dart';

/// 入力を正規化する(前後の空白を除き、大文字にする)。
String normalizeListerCode(String raw) => raw.trim().toUpperCase();

final RegExp _codePattern = RegExp(r'^LISTER(-[A-Z0-9]+)+$');

/// `LISTER-XXXX-XXXX` 形式かをゆるく確認する(桁数は見ない。最終判断はサーバー)。
bool looksLikeListerCode(String normalized) =>
    _codePattern.hasMatch(normalized);

/// S-10 承認コード登録シート。イベント掲載タブと設定画面の両方から [show] で開く。
///
/// 成功すると端末にコードを保存し(掲載管理タブが出る)、掲載管理タブへ移動する。
class CodeRegisterSheet extends ConsumerStatefulWidget {
  const CodeRegisterSheet({super.key});

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const CodeRegisterSheet(),
    );
  }

  @override
  ConsumerState<CodeRegisterSheet> createState() => _CodeRegisterSheetState();
}

class _CodeRegisterSheetState extends ConsumerState<CodeRegisterSheet> {
  final _controller = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(analyticsProvider).log(AnalyticsEvents.screenView, {
      AnalyticsKeys.screen: AnalyticsScreens.codeRegister,
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _register() async {
    if (_busy) return;
    final code = normalizeListerCode(_controller.text);
    if (!looksLikeListerCode(code)) {
      setState(() => _error = 'コードの形式を確認してください(例: LISTER-XXXX-XXXX)');
      return;
    }
    // await をまたいで使うものは先に取り出す(シートが閉じられても処理を完了できるように)。
    final repository = ref.read(listerRepositoryProvider);
    final listerCode = ref.read(listerCodeProvider.notifier);
    final analytics = ref.read(analyticsProvider);
    final tab = ref.read(selectedTabProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await repository.verify(code);
      if (!result.valid) {
        _fail('コードが見つかりません');
        return;
      }
      await listerCode.set(code);
      analytics.log(AnalyticsEvents.listerCodeRegistered);
      tab.select(MainTab.listings);
      messenger.showSnackBar(const SnackBar(content: Text('掲載管理が使えるようになりました')));
      if (mounted) navigator.pop();
    } on ApiException catch (e) {
      _fail(e.code == 'NOT_FOUND' ? 'コードが見つかりません' : e.message);
    }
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
          Text('掲載者コードを登録', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          Text('運営から届いたコードを入力してください。', style: theme.textTheme.bodyMedium),
          const SizedBox(height: 16),
          TextField(
            controller: _controller,
            enabled: !_busy,
            autofocus: true,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => _register(),
            decoration: InputDecoration(
              labelText: 'コード',
              hintText: 'LISTER-XXXX-XXXX',
              errorText: _error,
            ),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _register,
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
