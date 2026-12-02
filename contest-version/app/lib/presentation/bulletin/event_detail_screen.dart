import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../domain/models/group.dart';
import '../../domain/models/spot_post.dart';

/// イベント詳細画面
/// 掲示板のイベントカードをタップすると表示される。
/// 予約状態に応じて「予約済」「予約する」「予約不要」を分岐表示する。
/// 画面下部にイベント共有用QRコードを表示（DBから取得する前提）。
/// ConsumerStatefulWidgetに変更し「家族に共有」トグル状態を管理する。
class EventDetailScreen extends ConsumerStatefulWidget {
  final Event event;

  const EventDetailScreen({super.key, required this.event});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen> {
  /// 予約時に家族グループに共有するかのフラグ（デフォルトtrue）
  bool _shareWithFamily = true;

  @override
  Widget build(BuildContext context) {
    // 予約済みイベントIDセットを監視
    final reservedIds = ref.watch(reservedEventIdsProvider);

    // DBから取得する前提のQR URI（実際にはAPIから返却される）
    final eventQrUri = 'ehime-navi://event/${widget.event.id}';

    return Scaffold(
      appBar: AppBar(
        title: const Text('イベント詳細'),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // カテゴリの画像（プレースホルダー: 色付きコンテナ + アイコン）
            Container(
              width: double.infinity,
              height: 180,
              decoration: BoxDecoration(
                color: _categoryColor(widget.event.category).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_categoryIcon(widget.event.category), size: 64, color: _categoryColor(widget.event.category)),
                    const SizedBox(height: 8),
                    Text(widget.event.category, style: TextStyle(color: _categoryColor(widget.event.category), fontWeight: FontWeight.bold)),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // イベントタイトル
            Text(
              widget.event.title,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
            ),
            const SizedBox(height: 12),

            // 概要テキスト（EventProviderのgetEventDetailから取得）
            _buildDescriptionSection(context, ref),
            const SizedBox(height: 12),

            // カテゴリ
            Chip(
              label: Text(widget.event.category),
              backgroundColor:
                  Theme.of(context).colorScheme.primaryContainer,
            ),
            const SizedBox(height: 16),

            // 日時
            Row(
              children: [
                Icon(Icons.calendar_today,
                    size: 18, color: Colors.grey.shade600),
                const SizedBox(width: 8),
                Text(
                  '${widget.event.dateTime.year}年${widget.event.dateTime.month}月${widget.event.dateTime.day}日',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 場所
            Row(
              children: [
                Icon(Icons.location_on, size: 18, color: Colors.grey.shade600),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    widget.event.location.address ?? '愛媛県内',
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),

            // 予約状態に応じた分岐表示
            _buildReservationSection(context, ref, reservedIds),

            const SizedBox(height: 16),

            // LocaLens投稿セクション（折りたたみ式）
            _buildLocaLensPostsSection(context, ref),

            const SizedBox(height: 16),

            // ホームページリンク
            ListTile(
              leading: const Icon(Icons.link),
              title: const Text('イベントホームページ'),
              trailing: const Icon(Icons.open_in_new),
              onTap: () {
                // URL起動（url_launcher使用）
                // プレースホルダー: SnackBar表示
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('ホームページを開きます')),
                );
              },
            ),
            // グループ共有ボタン
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('グループに共有'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                // グループ選択ダイアログ → 共有
                _showShareToGroupDialog(context, ref);
              },
            ),

            const SizedBox(height: 16),
            const Divider(),
            const SizedBox(height: 16),

            // QRコード共有セクション
            Center(
              child: Column(
                children: [
                  Text(
                    'イベント共有QRコード',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'このQRを読み取ってもらうとイベント情報を共有できます',
                    style: Theme.of(context).textTheme.bodySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(12),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.1),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: QrImageView(
                      data: eventQrUri,
                      version: QrVersions.auto,
                      size: 200,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '※ サーバーから取得されたQRコード',
                    style: TextStyle(
                      fontSize: 11,
                      color: Colors.grey.shade500,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  /// イベント説明文をEventProviderから動的に取得して表示する
  Widget _buildDescriptionSection(BuildContext context, WidgetRef ref) {
    final eventProvider = ref.watch(eventProviderInstance);
    return FutureBuilder<EventDetail>(
      future: eventProvider.getEventDetail(widget.event.id),
      builder: (context, snapshot) {
        if (snapshot.hasData) {
          return Text(
            snapshot.data!.description,
            style: Theme.of(context).textTheme.bodyMedium,
          );
        }
        return Text(
          '${widget.event.title}の詳細情報です。家族で楽しめるイベントです。',
          style: Theme.of(context).textTheme.bodyMedium,
        );
      },
    );
  }

  /// 予約状態に応じたUIセクションを構築する
  /// - 予約済み: 緑色の「予約済」バッジ（Chip）を表示
  /// - 予約必要かつ未予約: 「家族に共有」トグル + 「予約する」ボタンを表示
  /// - 予約不要: 灰色テキストで「予約不要」ラベルを表示
  Widget _buildReservationSection(
    BuildContext context,
    WidgetRef ref,
    Set<String> reservedIds,
  ) {
    if (reservedIds.contains(widget.event.id)) {
      // 予約済みの場合: 緑のChipバッジを表示
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Chip(
            avatar: const Icon(Icons.check_circle, color: Colors.white, size: 18),
            label: const Text(
              '予約済',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            backgroundColor: Colors.green,
          ),
        ],
      );
    } else if (widget.event.requiresReservation && !reservedIds.contains(widget.event.id)) {
      // 予約が必要だが未予約の場合: 「家族に共有」トグル + 「予約する」ボタンを表示
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 家族グループに共有するトグル
          SwitchListTile(
            title: const Text('家族グループに共有する'),
            value: _shareWithFamily,
            onChanged: (value) => setState(() => _shareWithFamily = value),
          ),
          const SizedBox(height: 8),
          // 予約ボタン
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () {
                // 予約IDを追加
                ref.read(reservedEventIdsProvider.notifier).addEventId(widget.event.id);
                // 家族共有がONの場合、家族グループにメッセージを送信
                if (_shareWithFamily) {
                  _shareEventToFamilyGroups(ref);
                }
                // 予約完了のSnackBarを表示
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('予約しました')),
                );
              },
              icon: const Icon(Icons.event_available),
              label: const Text('予約する'),
            ),
          ),
        ],
      );
    } else {
      // 予約不要の場合: 「スケジュールに追加」ボタンを表示
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '予約不要',
            style: TextStyle(
              color: Colors.grey.shade600,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          // 予約不要イベントでもスケジュールに追加できるボタン
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                // スケジュールに追加（予約済みIDに追加することでカレンダーに反映）
                ref.read(reservedEventIdsProvider.notifier).addEventId(widget.event.id);
                if (_shareWithFamily) {
                  _shareEventToFamilyGroups(ref);
                }
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('スケジュールに追加しました')),
                );
              },
              icon: const Icon(Icons.calendar_today),
              label: const Text('スケジュールに追加'),
            ),
          ),
        ],
      );
    }
  }

  /// 家族グループにイベント情報を共有する
  /// 複数の家族グループがある場合は選択ダイアログを表示（項目10）
  void _shareEventToFamilyGroups(WidgetRef ref) {
    final groupService = ref.read(groupServiceProvider);
    final familyGroups = groupService.allGroups
        .where((g) => g.type == GroupType.family)
        .toList();

    if (familyGroups.isEmpty) return;

    // 家族グループが1つなら自動共有（従来通り）
    if (familyGroups.length == 1) {
      _shareToSpecificFamilyGroup(ref, familyGroups.first);
      return;
    }

    // 家族グループが2つ以上なら選択ダイアログを表示
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('共有先の家族グループを選択'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: familyGroups.length,
            itemBuilder: (context, index) {
              final group = familyGroups[index];
              return ListTile(
                leading: const Icon(Icons.family_restroom,
                    color: Colors.orange),
                title: Text(group.name),
                subtitle: Text('${group.memberIds.length}人のメンバー'),
                onTap: () {
                  Navigator.pop(context);
                  _shareToSpecificFamilyGroup(ref, group);
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
        ],
      ),
    );
  }

  /// 指定した家族グループにイベント共有メッセージを送信する
  /// 項目5: テキストメッセージ「↓ 予約しました ↓」を先に送信し、その後にeventIdカードを送信
  void _shareToSpecificFamilyGroup(WidgetRef ref, AppGroup group) {
    final allMessages = ref.read(groupMessagesProvider);
    final updatedMessages = Map<String, List<MessageData>>.from(allMessages);

    final currentMessages =
        List<MessageData>.from(updatedMessages[group.groupId] ?? []);
    // テキストメッセージを先に追加
    currentMessages.add(MessageData(
      sender: 'お父さん',
      text: '↓ 予約しました ↓',
      timestamp: DateTime.now(),
      isSystemMessage: true,
    ));
    // eventIdカードメッセージを追加
    currentMessages.add(MessageData(
      sender: 'システム',
      text: '「${widget.event.title}」を予約しました',
      timestamp: DateTime.now(),
      isSystemMessage: true,
      eventId: widget.event.id,
    ));
    updatedMessages[group.groupId] = currentMessages;

    ref.read(groupMessagesProvider.notifier).state = updatedMessages;
  }

  /// グループ共有ダイアログを表示する
  /// 参加中のグループ一覧を表示し、選択するとメッセージとして共有する
  void _showShareToGroupDialog(BuildContext context, WidgetRef ref) {
    final groupService = ref.read(groupServiceProvider);
    final groups = groupService.allGroups;

    if (groups.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('参加中のグループがありません')),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('グループに共有'),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: groups.length,
            itemBuilder: (context, index) {
              final group = groups[index];
              return ListTile(
                leading: Icon(
                  group.type == GroupType.family
                      ? Icons.family_restroom
                      : Icons.groups,
                  color: group.type == GroupType.family
                      ? Colors.orange
                      : Colors.blue,
                ),
                title: Text(group.name),
                subtitle: Text(
                  group.type == GroupType.family ? 'ファミリー' : '一般',
                ),
                onTap: () {
                  // 選択されたグループにメッセージとして共有
                  _shareEventToGroup(ref, group);
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '「${widget.event.title}」を${group.name}に共有しました',
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
        ],
      ),
    );
  }

  /// 指定グループにイベント共有メッセージを送信する
  /// 項目5: テキストメッセージ「↓ 共有しました ↓」を先に送信し、その後にeventIdカードを送信
  void _shareEventToGroup(WidgetRef ref, AppGroup group) {
    final allMessages = ref.read(groupMessagesProvider);
    final currentMessages =
        List<MessageData>.from(allMessages[group.groupId] ?? []);
    // テキストメッセージを先に追加
    currentMessages.add(MessageData(
      sender: 'お父さん',
      text: '↓ 共有しました ↓',
      timestamp: DateTime.now(),
      isSystemMessage: true,
    ));
    // eventIdカードメッセージを追加
    currentMessages.add(MessageData(
      sender: 'お父さん',
      text: '${widget.event.title}を共有しました',
      timestamp: DateTime.now(),
      eventId: widget.event.id,
    ));

    ref.read(groupMessagesProvider.notifier).state = {
      ...allMessages,
      group.groupId: currentMessages,
    };
  }

  /// LocaLens投稿セクション（折りたたみ式ウィンドウ）
  /// 当該イベントに紐づく投稿のみを表示する
  Widget _buildLocaLensPostsSection(BuildContext context, WidgetRef ref) {
    final postService = ref.watch(postServiceProvider);

    return FutureBuilder<List<SpotPost>>(
      future: postService.getPostsByEventId(widget.event.id),
      builder: (context, snapshot) {
        final posts = snapshot.data ?? [];
        final postCount = posts.length;

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF0ECF8)),
          ),
          child: Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 16),
              title: Row(
                children: [
                  const Icon(Icons.photo_camera, size: 20, color: Color(0xFF7B61FF)),
                  const SizedBox(width: 8),
                  Text(
                    'みんなの投稿（$postCount件）',
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF1A1A2E),
                    ),
                  ),
                ],
              ),
              children: [
                if (postCount == 0)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'まだ投稿はありません',
                      style: TextStyle(color: Color(0xFF9898B0), fontSize: 14),
                    ),
                  )
                else
                  SizedBox(
                    height: 300,
                    child: ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: postCount,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final post = posts[index];
                        return _buildPostCard(context, post);
                      },
                    ),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  /// 投稿カード（コンパクト表示）
  Widget _buildPostCard(BuildContext context, SpotPost post) {
    final nickname = post.nickname;
    final text = post.text;
    final wantCount = post.wantToGoCount;
    final createdAt = post.createdAt;
    final imageUrl = post.imageUrl;

    final timeAgo = _formatTimeAgo(createdAt);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F6FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // サムネイル（画像がある場合）
          if (imageUrl != null && imageUrl.isNotEmpty) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: Container(
                width: 48,
                height: 48,
                color: Colors.grey.shade200,
                child: const Icon(Icons.image, color: Colors.grey),
              ),
            ),
            const SizedBox(width: 12),
          ],
          // テキスト部分
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      '👤 $nickname',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4A4A6A),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      timeAgo,
                      style: const TextStyle(fontSize: 11, color: Color(0xFF9898B0)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  text,
                  style: const TextStyle(fontSize: 14, color: Color(0xFF1A1A2E)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Text(
                  '❤️ $wantCount 行きたい',
                  style: const TextStyle(fontSize: 12, color: Color(0xFFE91E63)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 経過時間を日本語で表示する
  String _formatTimeAgo(DateTime dateTime) {
    final diff = DateTime.now().difference(dateTime);
    if (diff.inMinutes < 1) return 'たった今';
    if (diff.inMinutes < 60) return '${diff.inMinutes}分前';
    if (diff.inHours < 24) return '${diff.inHours}時間前';
    if (diff.inDays < 7) return '${diff.inDays}日前';
    return '${dateTime.month}/${dateTime.day}';
  }

  /// カテゴリに応じた色を返すヘルパーメソッド
  Color _categoryColor(String category) {
    switch (category) {
      case 'アウトドア': return const Color(0xFF4CAF50);
      case 'インドア': return const Color(0xFF2196F3);
      case '芸術': return const Color(0xFF9C27B0);
      case '体験イベント': return const Color(0xFFFF9800);
      case 'アトラクション': return const Color(0xFFE91E63);
      default: return Colors.grey;
    }
  }

  /// カテゴリに応じたアイコンを返すヘルパーメソッド
  IconData _categoryIcon(String category) {
    switch (category) {
      case 'アウトドア': return Icons.park;
      case 'インドア': return Icons.home;
      case '芸術': return Icons.palette;
      case '体験イベント': return Icons.celebration;
      case 'アトラクション': return Icons.attractions;
      default: return Icons.event;
    }
  }
}
