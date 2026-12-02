import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/group.dart';
import 'family_chat_screen.dart';
import 'general_group_screen.dart';

/// グループリスト画面
/// ファミリーグループと一般グループをセクション見出しで区切って表示する。
/// グループカードにはアイコンで種別（家族=family_restroom、一般=groups）を区別表示。
class GroupListScreen extends ConsumerStatefulWidget {
  const GroupListScreen({super.key});

  @override
  ConsumerState<GroupListScreen> createState() => _GroupListScreenState();
}

class _GroupListScreenState extends ConsumerState<GroupListScreen> {
  @override
  Widget build(BuildContext context) {
    final groupService = ref.watch(groupServiceProvider);
    final groups = groupService.allGroups;
    // グループリスト変更通知を監視（削除・作成・参加時に再描画）
    ref.watch(groupListRevisionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('グループ'),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.transparent,
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () {},
          ),
        ],
      ),
      extendBodyBehindAppBar: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.3, 1.0],
          ),
        ),
        child: SafeArea(child: _buildGroupList(context, groups)),
      ),
      floatingActionButton: Container(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          gradient: LinearGradient(
            colors: [Color(0xFFFF7B6B), Color(0xFFFF9BAB)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: FloatingActionButton(
          onPressed: () => _showJoinGroupDialog(context, ref),
          tooltip: '招待コードで参加',
          backgroundColor: Colors.transparent,
          elevation: 0,
          child: const Icon(Icons.login, color: Colors.white),
        ),
      ),
    );
  }

  /// ファミリーグループと一般グループをセクション見出しで縦に区切って表示する
  Widget _buildGroupList(BuildContext context, List<AppGroup> groups) {
    // グループを種別ごとに分離
    final familyGroups = groups
        .where((g) => g.type == GroupType.family)
        .toList();
    final generalGroups = groups
        .where((g) => g.type == GroupType.general)
        .toList();

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // グループ作成ボタン（ピンクアウトライン）
        SizedBox(
          height: 52,
          width: double.infinity,
          child: OutlinedButton.icon(
            onPressed: () => _showCreateGroupDialog(context, ref),
            icon: const Icon(Icons.add),
            label: const Text('グループを作成'),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF7B61FF),
              side: const BorderSide(color: Color(0xFFFFB8C6), width: 1.5),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),

        // ─── ファミリーグループセクション ───
        _buildSectionHeader(
          context,
          'ファミリー',
          Icons.people,
          const Color(0xFF7B61FF),
        ),
        const SizedBox(height: 8),
        if (familyGroups.isEmpty)
          _buildEmptySection('ファミリーグループがありません')
        else
          ...familyGroups.map((group) => _buildGroupCard(context, group)),

        const SizedBox(height: 24),

        // ─── 一般グループセクション ───
        _buildSectionHeader(
          context,
          '一般グループ',
          Icons.people_outline,
          const Color(0xFF7B61FF),
        ),
        const SizedBox(height: 8),
        if (generalGroups.isEmpty)
          _buildEmptySection('一般グループがありません')
        else
          ...generalGroups.map((group) => _buildGroupCard(context, group)),
      ],
    );
  }

  /// セクション見出しウィジェットを構築する
  Widget _buildSectionHeader(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
  ) {
    return Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 8),
        Text(
          title,
          style: Theme.of(context).textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Divider(color: color.withValues(alpha: 0.3))),
      ],
    );
  }

  /// 空セクション表示
  Widget _buildEmptySection(String message) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Center(
        child: Text(
          message,
          style: TextStyle(color: Colors.grey.shade500, fontSize: 13),
        ),
      ),
    );
  }

  /// グループカードウィジェットを構築する
  Widget _buildGroupCard(BuildContext context, AppGroup group) {
    final isFamily = group.type == GroupType.family;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: isFamily
                  ? [const Color(0xFF7B61FF), const Color(0xFFB48CFF)]
                  : [const Color(0xFF4DACF7), const Color(0xFF82C8FF)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
          child: Icon(
            isFamily ? Icons.people : Icons.groups,
            color: Colors.white,
            size: 22,
          ),
        ),
        title: Text(
          group.name,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${isFamily ? 'ファミリー' : '一般'} · ${group.memberIds.length}人のメンバー',
          style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
        ),
        trailing: group.status == GroupStatus.archived
            ? const Chip(label: Text('アーカイブ', style: TextStyle(fontSize: 10)))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.qr_code, size: 20),
                    tooltip: 'QRで招待',
                    onPressed: () => _showInviteQrDialog(context, group),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
        onTap: group.status == GroupStatus.active
            ? () => _navigateToGroup(context, group)
            : null,
      ),
    );
  }

  /// グループタップ時の遷移処理
  void _navigateToGroup(BuildContext context, AppGroup group) {
    if (group.type == GroupType.family) {
      Navigator.of(context)
          .push(
            MaterialPageRoute(builder: (_) => FamilyChatScreen(group: group)),
          )
          .then((_) {
            // 画面復帰時にリスト再描画（グループ削除対応）
            setState(() {});
          });
    } else {
      Navigator.of(context)
          .push(
            MaterialPageRoute(builder: (_) => GeneralGroupScreen(group: group)),
          )
          .then((_) {
            // 画面復帰時にリスト再描画（グループ削除対応）
            setState(() {});
          });
    }
  }

  /// 招待コード参加ダイアログ（QRコード読み取りボタン統合: 項目2）
  void _showJoinGroupDialog(BuildContext context, WidgetRef ref) {
    final codeController = TextEditingController();
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('グループに参加'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: codeController,
              decoration: const InputDecoration(
                labelText: '招待コード',
                hintText: '招待コードを入力',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () async {
              final code = codeController.text.trim();
              if (code.isNotEmpty) {
                final groupService = ref.read(groupServiceProvider);
                final userId = ref.read(currentUserIdProvider);
                // 参加前のグループ数を記録して成功/失敗を判定
                final beforeCount = groupService.allGroups.length;
                await groupService.joinGroup(userId: userId, inviteCode: code);
                final afterCount = groupService.allGroups.length;
                // メンバーが増加したか、グループ数が増加したかで成功判定
                final joined =
                    afterCount > beforeCount ||
                    groupService.allGroups.any(
                      (g) =>
                          g.inviteCode == code && g.memberIds.contains(userId),
                    );
                if (context.mounted) {
                  Navigator.pop(context);
                  if (joined) {
                    setState(() {}); // リスト再描画
                    // グループリスト変更通知
                    ref.read(groupListRevisionProvider.notifier).state++;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('グループに参加しました')),
                    );
                  } else {
                    // 無効な招待コードの場合エラー表示
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('無効な招待コードです'),
                        backgroundColor: Colors.red,
                      ),
                    );
                  }
                }
              }
            },
            child: const Text('参加'),
          ),
        ],
      ),
    );
  }

  /// グループ作成ダイアログ（GroupType選択付き）
  void _showCreateGroupDialog(BuildContext context, WidgetRef ref) {
    final nameController = TextEditingController();
    GroupType selectedType = GroupType.family;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('グループを作成'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // グループ種別選択（SegmentedButton）
                  SegmentedButton<GroupType>(
                    segments: const [
                      ButtonSegment(
                        value: GroupType.family,
                        icon: Icon(Icons.family_restroom),
                        label: Text('ファミリー'),
                      ),
                      ButtonSegment(
                        value: GroupType.general,
                        icon: Icon(Icons.groups),
                        label: Text('一般'),
                      ),
                    ],
                    selected: {selectedType},
                    onSelectionChanged: (selection) {
                      setDialogState(() {
                        selectedType = selection.first;
                      });
                    },
                  ),
                  const SizedBox(height: 16),
                  // グループ名入力
                  TextField(
                    controller: nameController,
                    decoration: const InputDecoration(
                      labelText: 'グループ名',
                      hintText: 'グループ名を入力',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('キャンセル'),
                ),
                FilledButton(
                  onPressed: () async {
                    final name = nameController.text.trim();
                    if (name.isNotEmpty) {
                      final groupService = ref.read(groupServiceProvider);
                      final userId = ref.read(currentUserIdProvider);
                      await groupService.createGroup(
                        type: selectedType,
                        name: name,
                        creatorId: userId,
                      );
                      if (context.mounted) {
                        Navigator.pop(context);
                        setState(() {}); // リスト再描画
                        // グループリスト変更通知
                        ref.read(groupListRevisionProvider.notifier).state++;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('「$name」を作成しました')),
                        );
                      }
                    }
                  },
                  child: const Text('作成'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// 招待QRコードダイアログ
  void _showInviteQrDialog(BuildContext context, AppGroup group) {
    final inviteUri = 'ehime-navi://invite/${group.inviteCode}';
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Row(
          children: [
            const Icon(Icons.qr_code, color: Color(0xFFFF8C00)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${group.name} に招待',
                style: const TextStyle(fontSize: 18),
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: 250,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: SizedBox(
                  width: 200,
                  height: 200,
                  child: QrImageView(
                    data: inviteUri,
                    version: QrVersions.auto,
                    size: 200,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                '招待コード: ${group.inviteCode}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'このQRを読み取ってもらうと\nグループに参加できます',
                style: Theme.of(context).textTheme.bodySmall,
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('閉じる'),
          ),
        ],
      ),
    );
  }
}
