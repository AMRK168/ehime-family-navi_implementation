import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/spot_post.dart';
import '../../domain/models/user_account.dart';

/// ユーザープロフィール閲覧画面
/// ヘッダー（アイコン、表示名、一言、バッジ、閲覧数、投稿数）+ 過去の投稿一覧
class UserProfileScreen extends ConsumerWidget {
  final String userId;
  final String displayName;
  final String? avatarUrl;
  final String bio;
  final AccountType accountType;

  const UserProfileScreen({
    super.key,
    required this.userId,
    required this.displayName,
    this.avatarUrl,
    this.bio = '',
    this.accountType = AccountType.consumer,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final postsAsync = ref.watch(postsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(displayName),
      ),
      body: postsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('エラー: $e')),
        data: (allPosts) {
          // このユーザーの投稿のみフィルタ（モック: nickname一致で判定）
          final userPosts = allPosts
              .where((post) => post.nickname == displayName)
              .toList();

          return ListView(
            children: [
              // ─── ヘッダー ───
              _buildProfileHeader(context, userPosts.length),
              const Divider(),
              // ─── 過去の投稿一覧 ───
              if (userPosts.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      '投稿はまだありません',
                      style: TextStyle(color: Colors.grey),
                    ),
                  ),
                )
              else
                ...userPosts.map((post) => _buildPostTile(context, post)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildProfileHeader(BuildContext context, int postCount) {
    // モック閲覧数
    final viewCount = postCount * 42; // ダミーデータ

    return Container(
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          // アイコン
          CircleAvatar(
            radius: 40,
            backgroundColor: Colors.grey.shade300,
            backgroundImage:
                avatarUrl != null ? NetworkImage(avatarUrl!) : null,
            child: avatarUrl == null
                ? const Icon(Icons.person, size: 40, color: Colors.white)
                : null,
          ),
          const SizedBox(height: 12),
          // 表示名 + バッジ
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                displayName,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(width: 8),
              _buildBadge(context),
            ],
          ),
          const SizedBox(height: 8),
          // 一言
          if (bio.isNotEmpty)
            Text(
              bio,
              style: TextStyle(
                fontSize: 14,
                color: Colors.grey.shade700,
              ),
              textAlign: TextAlign.center,
            ),
          const SizedBox(height: 16),
          // 閲覧数 / 投稿数
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _buildStatChip(Icons.visibility, '$viewCount', '閲覧数'),
              const SizedBox(width: 24),
              _buildStatChip(Icons.article, '$postCount', '投稿数'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBadge(BuildContext context) {
    String badge;
    Color color;
    switch (accountType) {
      case AccountType.consumer:
        badge = '🟢';
        color = Colors.green;
      case AccountType.regionalBusiness:
        badge = '🟠';
        color = Colors.orange;
      case AccountType.specialBusiness:
        badge = '🟣';
        color = Colors.purple;
      case AccountType.education:
        badge = '🔵';
        color = Colors.blue;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        '$badge ${accountType.label}',
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  Widget _buildStatChip(IconData icon, String value, String label) {
    return Column(
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: Colors.grey.shade600),
            const SizedBox(width: 4),
            Text(
              value,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
        ),
      ],
    );
  }

  Widget _buildPostTile(BuildContext context, SpotPost post) {
    return ListTile(
      leading: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: Colors.grey.shade200,
          borderRadius: BorderRadius.circular(8),
        ),
        child: const Icon(Icons.photo, color: Colors.grey),
      ),
      title: Text(
        post.spotName,
        style: const TextStyle(fontWeight: FontWeight.w600),
      ),
      subtitle: Text(
        post.text,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        _formatDate(post.createdAt),
        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
      ),
    );
  }

  String _formatDate(DateTime dt) {
    return '${dt.month}/${dt.day}';
  }
}
