import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';

/// SNSプロフィール設定画面
/// アイコン・ニックネーム・ひとこと・Instagram連携を設定する。
class SnsProfileSettingsScreen extends ConsumerStatefulWidget {
  const SnsProfileSettingsScreen({super.key});

  @override
  ConsumerState<SnsProfileSettingsScreen> createState() =>
      _SnsProfileSettingsScreenState();
}

class _SnsProfileSettingsScreenState
    extends ConsumerState<SnsProfileSettingsScreen> {
  late TextEditingController _nicknameController;
  late TextEditingController _bioController;

  @override
  void initState() {
    super.initState();
    final profile = ref.read(currentUserProfileProvider);
    _nicknameController = TextEditingController(text: profile.displayName);
    _bioController = TextEditingController(text: profile.bio);
  }

  @override
  void dispose() {
    _nicknameController.dispose();
    _bioController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(currentUserProfileProvider);
    final isInstagramLinked = ref.watch(instagramLinkedProvider);
    final instagramAccount = ref.watch(instagramAccountNameProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('SNSプロフィール設定'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // ─── アイコン設定 ───
          Center(
            child: GestureDetector(
              onTap: _selectAvatar,
              child: Column(
                children: [
                  CircleAvatar(
                    radius: 48,
                    backgroundColor: Colors.grey.shade300,
                    backgroundImage: profile.avatarUrl != null
                        ? NetworkImage(profile.avatarUrl!)
                        : null,
                    child: profile.avatarUrl == null
                        ? const Icon(Icons.person, size: 48, color: Colors.white)
                        : null,
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'タップして変更',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // ─── ニックネーム ───
          Text(
            'ニックネーム',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _nicknameController,
            maxLength: 20,
            decoration: const InputDecoration(
              hintText: 'ニックネームを入力（20文字まで）',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_nicknameController.text.length}/20文字',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(height: 16),

          // ─── ひとこと ───
          Text(
            'ひとこと',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          TextFormField(
            controller: _bioController,
            maxLength: 100,
            maxLines: 3,
            decoration: const InputDecoration(
              hintText: '自己紹介を入力（100文字まで）',
              border: OutlineInputBorder(),
              counterText: '',
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${_bioController.text.length}/100文字',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
            ),
          ),
          const SizedBox(height: 24),

          // ─── Instagram連携 ───
          Text(
            'Instagram連携',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
          ),
          const SizedBox(height: 8),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Instagram連携'),
                    subtitle: isInstagramLinked
                        ? Text('連携中: @$instagramAccount')
                        : const Text('未連携'),
                    value: isInstagramLinked,
                    onChanged: (value) {
                      if (value) {
                        // 連携フロー（プレースホルダー）
                        _linkInstagram();
                      } else {
                        _unlinkInstagram();
                      }
                    },
                  ),
                  if (isInstagramLinked)
                    TextButton(
                      onPressed: _unlinkInstagram,
                      child: const Text(
                        '連携解除',
                        style: TextStyle(color: Colors.red),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 32),

          // ─── 保存ボタン ───
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: _save,
              child: const Text('保存する'),
            ),
          ),
        ],
      ),
    );
  }

  void _selectAvatar() {
    // 画像選択プレースホルダー
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('画像選択機能は今後実装予定です')),
    );
  }

  void _linkInstagram() {
    // Instagram OAuth プレースホルダー
    ref.read(instagramLinkedProvider.notifier).state = true;
    ref.read(instagramAccountNameProvider.notifier).state = 'mikan_papa_ehime';
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Instagram連携しました（モック）')),
    );
  }

  void _unlinkInstagram() {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('連携解除'),
        content: const Text('Instagram連携を解除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () {
              ref.read(instagramLinkedProvider.notifier).state = false;
              ref.read(instagramAccountNameProvider.notifier).state = '';
              Navigator.pop(context);
            },
            child: const Text('解除する'),
          ),
        ],
      ),
    );
  }

  void _save() {
    final nickname = _nicknameController.text.trim();
    final bio = _bioController.text.trim();

    if (nickname.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('ニックネームを入力してください')),
      );
      return;
    }

    final currentProfile = ref.read(currentUserProfileProvider);
    ref.read(currentUserProfileProvider.notifier).state =
        currentProfile.copyWith(
      displayName: nickname,
      bio: bio,
    );

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('プロフィールを保存しました')),
    );
    Navigator.pop(context);
  }
}
