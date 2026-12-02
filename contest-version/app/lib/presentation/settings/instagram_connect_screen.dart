import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';

/// Instagram連携設定画面
///
/// 動作フロー:
/// 1. デフォルト: 全ユーザー連携OFF → LocaLens内で完結（認証不要）
/// 2. ユーザーが「Instagramと連携する」を押す → 「準備中です」メッセージ表示（将来OAuth認証画面）
/// 3. 将来: 認証成功 → トークン保存 → 連携ON状態
/// 4. 連携ON時: 「連携を解除する」ボタン表示 → 確認ダイアログ → 解除
/// 5. 連携OFFに戻す → トークン破棄 → LocaLens内完結に戻る
class InstagramConnectScreen extends ConsumerStatefulWidget {
  const InstagramConnectScreen({super.key});

  @override
  ConsumerState<InstagramConnectScreen> createState() =>
      _InstagramConnectScreenState();
}

class _InstagramConnectScreenState
    extends ConsumerState<InstagramConnectScreen> {
  bool _isConnected = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    // 設定から連携状態を読み込み
    final linked = ref.read(instagramLinkedProvider);
    setState(() {
      _isConnected = linked;
      _isLoading = false;
    });
  }

  Future<void> _connect() async {
    // 将来: OAuth認証フローを起動
    // 現時点: 準備中メッセージ
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Instagram API連携は準備中です。将来のアップデートで有効化されます。',
          ),
          duration: Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _disconnect() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Instagram連携を解除'),
        content: const Text(
          '連携を解除すると、Instagramからの投稿取り込みが停止されます。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            child: const Text('解除する'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      ref.read(instagramLinkedProvider.notifier).state = false;
      ref.read(instagramAccountNameProvider.notifier).state = '';
      setState(() => _isConnected = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Instagram連携を解除しました')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Instagram連携'), centerTitle: true),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ステータスカード
                  Card(
                    child: ListTile(
                      leading: Icon(
                        _isConnected ? Icons.check_circle : Icons.link_off,
                        color: _isConnected ? Colors.green : Colors.grey,
                        size: 32,
                      ),
                      title: Text(_isConnected ? '連携中' : '未連携'),
                      subtitle: Text(
                        _isConnected
                            ? 'Instagramの投稿を取り込み可能です'
                            : '連携するとInstagramの投稿をLocaLensに取り込めます',
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),

                  // 説明
                  Text(
                    'Instagram連携について',
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    '• Instagramの投稿をLocaLensに取り込めます\n'
                    '• 取り込んだ投稿は投稿画面で選択して公開できます\n'
                    '• 連携にはInstagramアカウントの認証が必要です\n'
                    '• いつでも連携を解除できます',
                    style: TextStyle(fontSize: 14, height: 1.6),
                  ),
                  const SizedBox(height: 32),

                  // 接続/切断ボタン
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: _isConnected
                        ? OutlinedButton.icon(
                            onPressed: _disconnect,
                            icon: const Icon(Icons.link_off, color: Colors.red),
                            label: const Text(
                              '連携を解除する',
                              style: TextStyle(color: Colors.red),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: const BorderSide(color: Colors.red),
                            ),
                          )
                        : FilledButton.icon(
                            onPressed: _connect,
                            icon: const Icon(Icons.link),
                            label: const Text('Instagramと連携する'),
                          ),
                  ),
                ],
              ),
            ),
    );
  }
}
