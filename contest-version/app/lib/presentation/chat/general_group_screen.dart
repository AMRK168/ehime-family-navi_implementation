import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../config/feature_flags.dart';
import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../domain/models/group.dart';
import '../../domain/models/group_role.dart';
import '../../domain/models/user_account.dart';
import '../bulletin/event_detail_screen.dart';
import '../widgets/mini_profile_sheet.dart';

/// 一般グループ画面
/// TabBarで「チャット」タブと「投票」タブを切り替える。
/// 管理者が行き先候補やスケジュールを投稿し、
/// メンバーがリアクション・投票で参加する。
class GeneralGroupScreen extends ConsumerStatefulWidget {
  final AppGroup group;

  const GeneralGroupScreen({super.key, required this.group});

  @override
  ConsumerState<GeneralGroupScreen> createState() => _GeneralGroupScreenState();
}

class _GeneralGroupScreenState extends ConsumerState<GeneralGroupScreen>
    with SingleTickerProviderStateMixin {
  /// TabController: チャットタブと投票タブの切り替え管理
  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    // 2つのタブ（チャット・投票）を管理
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // groupListRevisionProviderをwatchしてグループ名変更時に再描画する
    ref.watch(groupListRevisionProvider);
    // AppBarタイトルにgroupServiceから最新のグループ名を取得
    final groupService = ref.watch(groupServiceProvider);
    final currentGroupName =
        groupService.allGroups
            .where((g) => g.groupId == widget.group.groupId)
            .map((g) => g.name)
            .firstOrNull ??
        widget.group.name;

    return Scaffold(
      appBar: AppBar(
        title: Text(currentGroupName),
        actions: [
          // PopupMenu: メンバー管理とグループ設定の2項目に分割
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'members') {
                // メンバー管理画面へ遷移
                _showMemberManagement(context);
              } else if (value == 'settings') {
                // グループ設定画面へ遷移（pop時にsetStateで再描画）
                _showGroupSettings(context);
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(value: 'members', child: Text('メンバー管理')),
              const PopupMenuItem(value: 'settings', child: Text('グループ設定')),
            ],
          ),
        ],
        // TabBar: チャットタブと投票タブ
        bottom: TabBar(
          controller: _tabController,
          tabs: const [
            Tab(icon: Icon(Icons.chat), text: 'チャット'),
            Tab(icon: Icon(Icons.how_to_vote), text: '投票'),
          ],
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [Color(0xFFEDE8FF), Color(0xFFFFF0F5), Color(0xFFF8F6FF)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            stops: [0.0, 0.4, 1.0],
          ),
        ),
        child: TabBarView(
          controller: _tabController,
          children: [
            // チャットタブ
            _ChatView(group: widget.group),
            // 投票タブ
            _PollView(group: widget.group),
          ],
        ),
      ),
    );
  }

  /// グループ設定画面への遷移（グループ名変更・権限譲渡・デフォルト階級設定・グループ削除）
  /// pop時にsetStateでAppBarタイトルを即時反映する（項目5）
  void _showGroupSettings(BuildContext context) {
    // 修正: adminIdが現在のユーザーの場合のみownerとして扱う
    final myRole = GroupMemberRole(
      userId: 'user_001',
      groupId: widget.group.groupId,
      rank: widget.group.adminId == 'user_001'
          ? GroupRank.owner
          : GroupRank.member,
    );

    // メンバーリストをgroup.memberIdsから動的生成
    final members = _buildMemberRoles();

    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => _GroupSettingsPage(
              group: widget.group,
              myRole: myRole,
              members: members,
            ),
          ),
        )
        .then((_) {
          // グループ名変更後にAppBarタイトルを即座に更新する
          setState(() {});
        });
  }

  /// メンバー管理画面への遷移（メンバー一覧+招待+退会+階級変更のみ）
  void _showMemberManagement(BuildContext context) {
    final myRole = GroupMemberRole(
      userId: 'user_001',
      groupId: widget.group.groupId,
      rank: widget.group.adminId == 'user_001'
          ? GroupRank.owner
          : GroupRank.member,
    );

    final members = _buildMemberRoles();

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => _MemberManagementPage(
          group: widget.group,
          myRole: myRole,
          members: members,
        ),
      ),
    );
  }

  /// メンバーロールリストを構築するヘルパー
  /// 項目7: user_001の階級はmyRoleと一致させる
  List<GroupMemberRole> _buildMemberRoles() {
    // user_001の階級をadminIdから決定（myRoleと同じロジック）
    final myRank = widget.group.adminId == 'user_001'
        ? GroupRank.owner
        : GroupRank.member;

    return widget.group.memberIds.map((memberId) {
      // デモグループの場合は既知の階級を割り当て
      if (widget.group.groupId == 'grp_001') {
        switch (memberId) {
          case 'user_001':
            return GroupMemberRole(
              userId: memberId,
              groupId: widget.group.groupId,
              rank: GroupRank.owner,
            );
          case 'user_002':
            return GroupMemberRole(
              userId: memberId,
              groupId: widget.group.groupId,
              rank: GroupRank.member,
            );
          default:
            return GroupMemberRole(
              userId: memberId,
              groupId: widget.group.groupId,
              rank: GroupRank.restricted,
            );
        }
      }
      // 新規グループの場合: user_001はmyRoleと一致させる
      if (memberId == 'user_001') {
        return GroupMemberRole(
          userId: memberId,
          groupId: widget.group.groupId,
          rank: myRank,
        );
      }
      return GroupMemberRole(
        userId: memberId,
        groupId: widget.group.groupId,
        rank: GroupRank.member,
      );
    }).toList();
  }
}

/// チャットタブ: グループチャットUI（Provider参照）
/// メッセージデータはgroupMessagesProviderで永続管理される
class _ChatView extends ConsumerStatefulWidget {
  final AppGroup group;

  const _ChatView({required this.group});

  @override
  ConsumerState<_ChatView> createState() => _ChatViewState();
}

class _ChatViewState extends ConsumerState<_ChatView> {
  final _messageController = TextEditingController();

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Providerからメッセージデータを取得
    final allMessages = ref.watch(groupMessagesProvider);
    final messages = allMessages[widget.group.groupId] ?? [];

    return Column(
      children: [
        // メッセージリスト
        Expanded(
          child: messages.isEmpty
              ? const Center(
                  child: Text(
                    'メッセージはまだありません',
                    style: TextStyle(color: Colors.grey),
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: messages.length,
                  itemBuilder: (context, index) {
                    final msg = messages[index];
                    return _buildMessageBubble(msg);
                  },
                ),
        ),
        // メッセージ入力エリア
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                blurRadius: 4,
                offset: const Offset(0, -2),
              ),
            ],
          ),
          child: SafeArea(
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _messageController,
                    decoration: InputDecoration(
                      hintText: 'メッセージを入力...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // 送信ボタン
                IconButton.filled(
                  onPressed: _sendMessage,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// メッセージバブルの構築
  Widget _buildMessageBubble(MessageData msg) {
    final sender = msg.sender;
    final text = msg.text;
    // モック: 現在のユーザーは「お父さん」
    final isMe = sender == 'お父さん';

    // イベント共有メッセージの場合はカードブロックで表示
    if (msg.eventId != null) {
      return _buildEventShareCard(context, msg);
    }

    if (msg.isSystemMessage) {
      // システムメッセージ: バッジ風表示（予約=緑バッジ、共有=青バッジ、その他=グレー）
      final isReservation = text.contains('予約しました');
      final isShare = text.contains('共有しました');
      final isEventMessage = isReservation || isShare;

      // バッジの色設定
      Color badgeColor;
      Color badgeTextColor;
      IconData badgeIcon;
      if (isReservation) {
        badgeColor = const Color(0xFF4CAF50);
        badgeTextColor = Colors.white;
        badgeIcon = Icons.event_available;
      } else if (isShare) {
        badgeColor = const Color(0xFF2196F3);
        badgeTextColor = Colors.white;
        badgeIcon = Icons.share;
      } else {
        badgeColor = Colors.grey.shade200;
        badgeTextColor = Colors.grey.shade700;
        badgeIcon = Icons.info_outline;
      }

      final bubble = Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        child: Center(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: badgeColor,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(badgeIcon, size: 16, color: badgeTextColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    text,
                    style: TextStyle(
                      fontSize: 13,
                      color: badgeTextColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isEventMessage) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 16, color: badgeTextColor),
                ],
              ],
            ),
          ),
        ),
      );

      // イベント関連メッセージならタップ可能にする
      if (isEventMessage) {
        return GestureDetector(
          onTap: () => _navigateToEventFromMessage(context, text),
          child: bubble,
        );
      }
      return bubble;
    }

    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isMe
              ? Theme.of(context).colorScheme.primary
              : Colors.grey.shade200,
          borderRadius: BorderRadius.circular(16),
        ),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.7,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!isMe)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: GestureDetector(
                  onTap: () {
                    if (FeatureFlags.enableMiniProfile) {
                      MiniProfileSheet.show(
                        context,
                        userId: sender,
                        displayName: sender,
                        bio: '',
                        accountType: AccountType.consumer,
                      );
                    }
                  },
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.person, size: 12, color: Colors.grey.shade600),
                      const SizedBox(width: 4),
                      Text(
                        sender,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: Colors.grey.shade600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            Text(
              text,
              style: TextStyle(color: isMe ? Colors.white : Colors.black87),
            ),
          ],
        ),
      ),
    );
  }

  /// イベント共有カードブロックを構築する
  /// eventIdが設定されたメッセージをリッチなカード形式で表示し、
  /// タップでEventDetailScreenに遷移する
  Widget _buildEventShareCard(BuildContext context, MessageData msg) {
    // eventsProviderからイベントを取得
    final eventsAsync = ref.watch(eventsProvider);
    final events = eventsAsync.valueOrNull ?? [];
    final event = events.where((e) => e.id == msg.eventId).firstOrNull;

    // イベントが見つからない場合はフォールバック表示
    if (event == null) {
      return Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.grey.shade100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Text(
          msg.text,
          style: TextStyle(fontSize: 13, color: Colors.grey.shade700),
        ),
      );
    }

    // イベントカードブロック（リッチ表示）
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => EventDetailScreen(event: event),
              ),
            );
          },
          child: SizedBox(
            height: 100,
            child: Row(
              children: [
                // 左: カテゴリ色 + アイコン
                Container(
                  width: 80,
                  color: _categoryColor(event.category).withValues(alpha: 0.15),
                  child: Center(
                    child: Icon(
                      _categoryIcon(event.category),
                      size: 32,
                      color: _categoryColor(event.category),
                    ),
                  ),
                ),
                // 右: イベント情報
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          msg.sender == 'システム' ? '予約しました' : '共有しました',
                          style: TextStyle(
                            fontSize: 10,
                            color: Colors.grey.shade600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          event.title,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          event.category,
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // 右端: シェブロン
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: Icon(Icons.chevron_right, color: Colors.grey),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// カテゴリに応じた色を返すヘルパーメソッド
  Color _categoryColor(String category) {
    switch (category) {
      case 'アウトドア':
        return const Color(0xFF4CAF50);
      case 'インドア':
        return const Color(0xFF2196F3);
      case '芸術':
        return const Color(0xFF9C27B0);
      case '体験イベント':
        return const Color(0xFFFF9800);
      case 'アトラクション':
        return const Color(0xFFE91E63);
      default:
        return Colors.grey;
    }
  }

  /// カテゴリに応じたアイコンを返すヘルパーメソッド
  IconData _categoryIcon(String category) {
    switch (category) {
      case 'アウトドア':
        return Icons.park;
      case 'インドア':
        return Icons.home;
      case '芸術':
        return Icons.palette;
      case '体験イベント':
        return Icons.celebration;
      case 'アトラクション':
        return Icons.attractions;
      default:
        return Icons.event;
    }
  }

  /// メッセージ送信処理（Provider更新）
  void _sendMessage() {
    final text = _messageController.text.trim();
    if (text.isEmpty) return;

    final groupId = widget.group.groupId;
    final allMessages = ref.read(groupMessagesProvider);
    final currentMessages = List<MessageData>.from(allMessages[groupId] ?? []);
    currentMessages.add(
      MessageData(sender: 'お父さん', text: text, timestamp: DateTime.now()),
    );

    // Provider更新
    ref.read(groupMessagesProvider.notifier).state = {
      ...allMessages,
      groupId: currentMessages,
    };
    _messageController.clear();
  }

  /// 共有・予約メッセージからイベント名を抽出し、イベント詳細画面へ遷移する
  void _navigateToEventFromMessage(BuildContext context, String messageText) {
    // メッセージテキストからイベント名を抽出
    // 形式: 「{イベント名}」を予約しました / {イベント名}を共有しました
    String? eventName;

    // 「」付きの形式を試す
    final quotedMatch = RegExp(r'「(.+?)」').firstMatch(messageText);
    if (quotedMatch != null) {
      eventName = quotedMatch.group(1);
    } else {
      // 「」なしの形式: {イベント名}を共有しました / {イベント名}を予約しました
      final unquotedMatch = RegExp(
        r'^(.+?)を(共有|予約)しました',
      ).firstMatch(messageText);
      if (unquotedMatch != null) {
        eventName = unquotedMatch.group(1);
      }
    }

    if (eventName == null) return;

    // eventsProviderからイベントを検索
    final eventsAsync = ref.read(eventsProvider);
    eventsAsync.whenData((events) {
      final matchedEvent = _findEventByName(events, eventName!);
      if (matchedEvent != null) {
        Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => EventDetailScreen(event: matchedEvent),
          ),
        );
      } else {
        // イベントが見つからない場合はSnackBarで通知
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('「$eventName」が見つかりませんでした')));
      }
    });
  }

  /// イベント名からイベントを検索する（部分一致対応）
  Event? _findEventByName(List<Event> events, String name) {
    // 完全一致を優先
    for (final event in events) {
      if (event.title == name) return event;
    }
    // 部分一致で検索
    for (final event in events) {
      if (event.title.contains(name) || name.contains(event.title)) {
        return event;
      }
    }
    return null;
  }
}

/// 投票タブ: 投票リストUI（Provider参照）
/// 投票データはgroupPollsProviderで永続管理される
class _PollView extends ConsumerStatefulWidget {
  final AppGroup group;

  const _PollView({required this.group});

  @override
  ConsumerState<_PollView> createState() => _PollViewState();
}

class _PollViewState extends ConsumerState<_PollView> {
  /// 各投票の選択状態を管理（pollId → 選択されたoptionIndex）
  final Map<String, int> _selectedOptions = {};

  @override
  Widget build(BuildContext context) {
    // Providerから投票データを取得
    final allPolls = ref.watch(groupPollsProvider);
    final polls = allPolls[widget.group.groupId] ?? [];
    final currentUserId = ref.watch(currentUserIdProvider);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // 投票セクションヘッダー
        Text(
          '投票一覧',
          style: Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        // 投票がない場合の表示
        if (polls.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Center(
                child: Text('投票はまだありません', style: TextStyle(color: Colors.grey)),
              ),
            ),
          ),
        // 投票カードリスト
        ...polls.map((poll) => _buildPollCard(poll, currentUserId)),
        const SizedBox(height: 16),
        // 新しい投票を作成ボタン（投票作成ダイアログを表示）
        OutlinedButton.icon(
          onPressed: () => _showCreatePollDialog(context),
          icon: const Icon(Icons.add),
          label: const Text('新しい投票を作成'),
        ),
      ],
    );
  }

  /// 投票カードの構築
  Widget _buildPollCard(PollData poll, String currentUserId) {
    final totalVotes = poll.votes.fold<int>(0, (sum, v) => sum + v);
    final hasVoted = poll.votedUserIds.contains(currentUserId);
    // 投票作成者またはグループオーナーかどうか
    final isCreator = poll.creatorId == currentUserId;
    final isOwner =
        widget.group.adminId == currentUserId ||
        (widget.group.memberIds.isNotEmpty &&
            widget.group.memberIds.first == currentUserId);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 投票タイトル行
            Row(
              children: [
                Icon(
                  Icons.how_to_vote,
                  color: poll.isOpen ? Colors.green : Colors.grey,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    poll.question,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                if (poll.isOpen)
                  const Chip(
                    label: Text('投票中', style: TextStyle(fontSize: 10)),
                    backgroundColor: Color(0xFFE8F5E9),
                  )
                else
                  Chip(
                    label: const Text('終了', style: TextStyle(fontSize: 10)),
                    backgroundColor: Colors.grey.shade200,
                  ),
              ],
            ),
            const SizedBox(height: 12),
            // 各選択肢の表示
            if (poll.isOpen && !hasVoted)
              RadioGroup<int>(
                groupValue: _selectedOptions[poll.id] ?? -1,
                onChanged: (int? value) {
                  if (value != null) {
                    setState(() {
                      _selectedOptions[poll.id] = value;
                    });
                  }
                },
                child: Column(
                  children: poll.options.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final label = entry.value;
                    final votes = poll.votes[idx];
                    final percentage = totalVotes > 0
                        ? (votes / totalVotes * 100)
                        : 0.0;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Radio<int>(value: idx),
                              Expanded(
                                child: Text(
                                  label,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ),
                              Text(
                                '$votes票 (${percentage.toStringAsFixed(0)}%)',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Colors.grey.shade600,
                                ),
                              ),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(left: 48.0),
                            child: LinearProgressIndicator(
                              value: percentage / 100,
                              backgroundColor: Colors.grey.shade200,
                            ),
                          ),
                        ],
                      ),
                    );
                  }).toList(),
                ),
              ),
            // 投票済みまたは終了時は結果のみ表示
            if (!poll.isOpen || (poll.isOpen && hasVoted))
              ...poll.options.asMap().entries.map((entry) {
                final idx = entry.key;
                final label = entry.value;
                final votes = poll.votes[idx];
                final percentage = totalVotes > 0
                    ? (votes / totalVotes * 100)
                    : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(label, style: const TextStyle(fontSize: 13)),
                          Text(
                            '$votes票 (${percentage.toStringAsFixed(0)}%)',
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.grey.shade600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        value: percentage / 100,
                        backgroundColor: Colors.grey.shade200,
                      ),
                    ],
                  ),
                );
              }),
            const SizedBox(height: 8),
            // アクションボタン行
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                // 投票済みの場合は「投票済み」表示
                if (poll.isOpen && hasVoted)
                  const Chip(
                    avatar: Icon(Icons.check, size: 16),
                    label: Text('投票済み', style: TextStyle(fontSize: 12)),
                  ),
                // 未投票かつオープンの場合は「投票する」ボタン
                if (poll.isOpen && !hasVoted)
                  ElevatedButton(
                    onPressed: _selectedOptions.containsKey(poll.id)
                        ? () => _vote(poll, currentUserId)
                        : null,
                    child: const Text('投票する'),
                  ),
                const SizedBox(width: 8),
                // 投票を締め切るボタン（作成者のみ、isOpen==true時）
                if (poll.isOpen && isCreator)
                  OutlinedButton(
                    onPressed: () => _closePoll(poll),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange,
                    ),
                    child: const Text('投票を締め切る'),
                  ),
                const SizedBox(width: 8),
                // 削除ボタン（作成者またはグループOwnerのみ）
                if (isCreator || isOwner)
                  IconButton(
                    icon: const Icon(Icons.delete, color: Colors.red, size: 20),
                    tooltip: '投票を削除',
                    onPressed: () => _deletePoll(poll),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// 投票実行（Provider更新）
  void _vote(PollData poll, String currentUserId) {
    final selectedIdx = _selectedOptions[poll.id];
    if (selectedIdx == null) return;

    final groupId = widget.group.groupId;
    final allPolls = ref.read(groupPollsProvider);
    final currentPolls = List<PollData>.from(allPolls[groupId] ?? []);

    final pollIndex = currentPolls.indexWhere((p) => p.id == poll.id);
    if (pollIndex == -1) return;

    // 投票数を更新
    final newVotes = List<int>.from(currentPolls[pollIndex].votes);
    newVotes[selectedIdx]++;
    // 投票済みユーザーを追加
    final newVotedUserIds = Set<String>.from(
      currentPolls[pollIndex].votedUserIds,
    )..add(currentUserId);

    currentPolls[pollIndex] = currentPolls[pollIndex].copyWith(
      votes: newVotes,
      votedUserIds: newVotedUserIds,
    );

    // Provider更新
    ref.read(groupPollsProvider.notifier).state = {
      ...allPolls,
      groupId: currentPolls,
    };

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('「${poll.options[selectedIdx]}」に投票しました！')),
    );
  }

  /// 投票を締め切る（Provider更新）
  void _closePoll(PollData poll) {
    final groupId = widget.group.groupId;
    final allPolls = ref.read(groupPollsProvider);
    final currentPolls = List<PollData>.from(allPolls[groupId] ?? []);

    final pollIndex = currentPolls.indexWhere((p) => p.id == poll.id);
    if (pollIndex == -1) return;

    currentPolls[pollIndex] = currentPolls[pollIndex].copyWith(isOpen: false);

    ref.read(groupPollsProvider.notifier).state = {
      ...allPolls,
      groupId: currentPolls,
    };

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('投票を締め切りました')));
  }

  /// 投票を削除する（Provider更新）
  void _deletePoll(PollData poll) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('投票を削除'),
        content: const Text('この投票を削除しますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () {
              final groupId = widget.group.groupId;
              final allPolls = ref.read(groupPollsProvider);
              final currentPolls = List<PollData>.from(allPolls[groupId] ?? []);
              currentPolls.removeWhere((p) => p.id == poll.id);

              ref.read(groupPollsProvider.notifier).state = {
                ...allPolls,
                groupId: currentPolls,
              };

              Navigator.pop(context);
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(const SnackBar(content: Text('投票を削除しました')));
            },
            child: const Text('削除する'),
          ),
        ],
      ),
    );
  }

  /// 投票作成ダイアログを表示する
  void _showCreatePollDialog(BuildContext context) {
    final questionController = TextEditingController();
    final optionControllers = [
      TextEditingController(),
      TextEditingController(),
    ];
    String? errorText;

    showDialog(
      context: context,
      builder: (_) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) {
            return AlertDialog(
              title: const Text('新しい投票を作成'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 質問入力
                    TextField(
                      controller: questionController,
                      decoration: const InputDecoration(
                        labelText: '質問',
                        hintText: '投票の質問を入力',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    // 選択肢入力フィールド
                    ...optionControllers.asMap().entries.map((entry) {
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: TextField(
                          controller: entry.value,
                          decoration: InputDecoration(
                            labelText: '選択肢${entry.key + 1}',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      );
                    }),
                    // 選択肢追加ボタン（最大5個まで）
                    if (optionControllers.length < 5)
                      TextButton.icon(
                        onPressed: () {
                          setDialogState(() {
                            optionControllers.add(TextEditingController());
                          });
                        },
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('選択肢を追加'),
                      ),
                    // エラーメッセージ表示
                    if (errorText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          errorText!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('キャンセル'),
                ),
                FilledButton(
                  onPressed: () {
                    final question = questionController.text.trim();
                    final options = optionControllers
                        .map((c) => c.text.trim())
                        .where((t) => t.isNotEmpty)
                        .toList();

                    // バリデーション: 質問が空の場合
                    if (question.isEmpty) {
                      setDialogState(() {
                        errorText = '質問を入力してください';
                      });
                      return;
                    }
                    // バリデーション: 選択肢が2未満の場合
                    if (options.length < 2) {
                      setDialogState(() {
                        errorText = '選択肢を2つ以上入力してください';
                      });
                      return;
                    }

                    // Provider経由で投票リストに追加
                    final groupId = widget.group.groupId;
                    final currentUserId = ref.read(currentUserIdProvider);
                    final allPolls = ref.read(groupPollsProvider);
                    final currentPolls = List<PollData>.from(
                      allPolls[groupId] ?? [],
                    );
                    currentPolls.add(
                      PollData(
                        id: const Uuid().v4(),
                        groupId: groupId,
                        creatorId: currentUserId,
                        question: question,
                        options: options,
                        votes: List.filled(options.length, 0),
                        votedUserIds: {},
                        isOpen: true,
                      ),
                    );

                    ref.read(groupPollsProvider.notifier).state = {
                      ...allPolls,
                      groupId: currentPolls,
                    };

                    Navigator.pop(dialogContext);
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(const SnackBar(content: Text('投票を作成しました')));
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
}

/// グループ設定ページ（グループ名変更・権限譲渡・デフォルト階級設定・グループ削除）
/// ConsumerStatefulWidgetに変更: 階級変更後の即時反映のため（項目7）
class _GroupSettingsPage extends ConsumerStatefulWidget {
  final AppGroup group;
  final GroupMemberRole myRole;
  final List<GroupMemberRole> members;

  const _GroupSettingsPage({
    required this.group,
    required this.myRole,
    required this.members,
  });

  @override
  ConsumerState<_GroupSettingsPage> createState() => _GroupSettingsPageState();
}

class _GroupSettingsPageState extends ConsumerState<_GroupSettingsPage> {
  /// メンバーリストをStateとして管理（階級変更後の即時反映用）
  late List<GroupMemberRole> _members;

  /// デフォルト階級の現在値（モック参照）
  GroupRank _defaultRank = GroupRank.member;

  @override
  void initState() {
    super.initState();
    _members = List.from(widget.members);
    // MockGroupServiceからデフォルト階級を取得
    _defaultRank = ref
        .read(groupServiceProvider)
        .getDefaultRank(widget.group.groupId);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('グループ設定'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 自分の権限表示
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Icon(
                    Icons.shield,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(width: 12),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('あなたの階級', style: TextStyle(fontSize: 12)),
                      Text(
                        '${widget.myRole.rank.label}（Lv.${widget.myRole.rank.level}）',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // グループ設定項目（グループ名変更・デフォルト階級・権限譲渡）
          _buildSettingTile(
            context,
            icon: Icons.edit,
            title: 'グループ名変更',
            enabled: widget.myRole.rank.level >= 5,
            onTap: () => _showRenameGroupDialog(context, ref),
          ),
          // デフォルト階級設定: subtitleに現在値を動的表示（項目6）
          _buildSettingTile(
            context,
            icon: Icons.admin_panel_settings,
            title: 'デフォルト階級設定',
            subtitle: '現在: ${_defaultRank.label}（Lv.${_defaultRank.level}）',
            enabled: widget.myRole.canSetDefaultRank,
            onTap: () => _showDefaultRankDialog(context, ref),
          ),
          _buildSettingTile(
            context,
            icon: Icons.swap_horiz,
            title: '権限譲渡',
            subtitle: 'グループ作成者権限を他のメンバーに譲渡',
            enabled: widget.myRole.canTransferOwnership,
            onTap: () => _showTransferOwnershipDialog(context, ref),
          ),

          const Divider(height: 32),

          // メンバー一覧（階級4以上のみ閲覧可能）
          if (widget.myRole.canViewMemberRanks) ...[
            Text(
              'メンバー階級一覧',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            // メンバーリストをStateから動的表示（階級変更時に即時反映）
            // 項目6: ニックネーム反映（自分のIDならニックネームを表示）
            ..._members.map((member) {
              final settings = ref.watch(userSettingsProvider);
              final displayName = member.userId == 'user_001'
                  ? (settings.nickname.isEmpty ? 'user_001' : settings.nickname)
                  : member.userId;
              return Card(
                margin: const EdgeInsets.only(bottom: 4),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: _rankColor(member.rank),
                    child: Text(
                      '${member.rank.level}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  title: Text(displayName),
                  subtitle: Text(member.rank.label),
                  trailing: widget.myRole.canModifyRankOf(member)
                      ? IconButton(
                          icon: const Icon(Icons.edit, size: 18),
                          onPressed: () =>
                              _showChangeRankDialog(context, ref, member),
                        )
                      : null,
                ),
              );
            }),
          ] else
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    Icon(Icons.lock, color: Colors.grey.shade400),
                    const SizedBox(width: 8),
                    Text(
                      'メンバー階級一覧は上位権限者のみ閲覧可能です',
                      style: TextStyle(color: Colors.grey.shade500),
                    ),
                  ],
                ),
              ),
            ),

          // グループ削除ボタン（Owner=rank5のみ表示）
          if (widget.myRole.rank.level >= 5) ...[
            const Divider(height: 32),
            ListTile(
              leading: const Icon(Icons.delete_forever, color: Colors.red),
              title: const Text('グループを削除', style: TextStyle(color: Colors.red)),
              subtitle: const Text('グループを完全に削除します'),
              onTap: () => _showDeleteGroupConfirmation(context, ref),
            ),
          ],
        ],
      ),
    );
  }

  /// グループ削除確認ダイアログを表示する
  void _showDeleteGroupConfirmation(BuildContext context, WidgetRef ref) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('グループを削除'),
        content: const Text('本当に削除しますか？この操作は取り消せません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await ref
                  .read(groupServiceProvider)
                  .deleteGroup(widget.group.groupId);
              // グループリスト変更通知をインクリメントして即時反映
              ref.read(groupListRevisionProvider.notifier).state++;
              if (context.mounted) {
                Navigator.pop(context); // ダイアログを閉じる
                Navigator.pop(context); // 設定画面を閉じる
                Navigator.pop(context); // グループ画面を閉じる
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(const SnackBar(content: Text('グループを削除しました')));
              }
            },
            child: const Text('削除する'),
          ),
        ],
      ),
    );
  }

  /// グループ名変更ダイアログ
  void _showRenameGroupDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController(text: widget.group.name);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('グループ名変更'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: '新しいグループ名',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isNotEmpty && newName != widget.group.name) {
                await ref
                    .read(groupServiceProvider)
                    .renameGroup(widget.group.groupId, newName);
                // グループリスト変更通知
                ref.read(groupListRevisionProvider.notifier).state++;
                if (context.mounted) {
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('グループ名を「$newName」に変更しました')),
                  );
                }
              }
            },
            child: const Text('保存'),
          ),
        ],
      ),
    );
  }

  /// デフォルト階級設定ダイアログ（現在値を初期値として表示: 項目6）
  void _showDefaultRankDialog(BuildContext context, WidgetRef ref) {
    GroupRank selectedRank = _defaultRank;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: const Text('デフォルト階級設定'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('新規メンバーの初期階級を選択してください'),
                const SizedBox(height: 16),
                DropdownButton<GroupRank>(
                  value: selectedRank,
                  isExpanded: true,
                  items:
                      [GroupRank.member, GroupRank.restricted, GroupRank.viewer]
                          .map(
                            (rank) => DropdownMenuItem(
                              value: rank,
                              child: Text('${rank.label}（Lv.${rank.level}）'),
                            ),
                          )
                          .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedRank = value);
                    }
                  },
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
                  await ref
                      .read(groupServiceProvider)
                      .setDefaultRank(widget.group.groupId, selectedRank);
                  // Stateを更新してsubtitleに即時反映（項目6）
                  setState(() {
                    _defaultRank = selectedRank;
                  });
                  if (context.mounted) {
                    Navigator.pop(context);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('デフォルト階級を「${selectedRank.label}」に設定しました'),
                      ),
                    );
                  }
                },
                child: const Text('保存'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 権限譲渡ダイアログ
  void _showTransferOwnershipDialog(BuildContext context, WidgetRef ref) {
    final otherMembers = _members
        .where((m) => m.userId != widget.myRole.userId)
        .toList();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('権限譲渡'),
        content: SizedBox(
          width: double.maxFinite,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Owner権限を譲渡するメンバーを選択してください'),
              const SizedBox(height: 12),
              ...otherMembers.map(
                (member) => ListTile(
                  title: Text(member.userId),
                  subtitle: Text(member.rank.label),
                  onTap: () {
                    Navigator.pop(context);
                    _confirmTransferOwnership(context, ref, member.userId);
                  },
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ],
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

  /// 権限譲渡確認ダイアログ
  void _confirmTransferOwnership(
    BuildContext context,
    WidgetRef ref,
    String newOwnerId,
  ) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('確認'),
        content: Text('$newOwnerId にOwner権限を譲渡しますか？\nこの操作は取り消せません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () async {
              await ref
                  .read(groupServiceProvider)
                  .transferOwnership(
                    groupId: widget.group.groupId,
                    currentOwnerId: widget.myRole.userId,
                    newOwnerId: newOwnerId,
                  );
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('$newOwnerId にOwner権限を譲渡しました')),
                );
              }
            },
            child: const Text('譲渡する'),
          ),
        ],
      ),
    );
  }

  /// 階級変更ダイアログ（変更後にメンバー一覧を即時反映: 項目7）
  void _showChangeRankDialog(
    BuildContext context,
    WidgetRef ref,
    GroupMemberRole member,
  ) {
    // 自分より下の階級のみ選択可能
    final availableRanks = GroupRank.values
        .where((r) => r.level < widget.myRole.rank.level && r.level >= 1)
        .toList();
    GroupRank selectedRank = member.rank;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text('${member.userId} の階級変更'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<GroupRank>(
                  value: availableRanks.contains(selectedRank)
                      ? selectedRank
                      : availableRanks.first,
                  isExpanded: true,
                  items: availableRanks
                      .map(
                        (rank) => DropdownMenuItem(
                          value: rank,
                          child: Text('${rank.label}（Lv.${rank.level}）'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedRank = value);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () {
                  // メンバーリストのStateを更新して即時反映（項目7）
                  setState(() {
                    final idx = _members.indexWhere(
                      (m) => m.userId == member.userId,
                    );
                    if (idx != -1) {
                      _members[idx] = GroupMemberRole(
                        userId: member.userId,
                        groupId: member.groupId,
                        rank: selectedRank,
                      );
                    }
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${member.userId} の階級を「${selectedRank.label}」に変更しました',
                      ),
                    ),
                  );
                },
                child: const Text('変更'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 設定項目タイルの構築
  Widget _buildSettingTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Icon(icon, color: enabled ? null : Colors.grey.shade400),
      title: Text(
        title,
        style: TextStyle(color: enabled ? null : Colors.grey.shade400),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle,
              style: TextStyle(
                color: enabled ? Colors.grey.shade600 : Colors.grey.shade300,
              ),
            )
          : null,
      trailing: enabled
          ? const Icon(Icons.chevron_right)
          : Icon(Icons.lock, size: 16, color: Colors.grey.shade400),
      onTap: enabled ? onTap : null,
    );
  }

  /// 階級に応じた色を返す
  Color _rankColor(GroupRank rank) {
    switch (rank) {
      case GroupRank.owner:
        return Colors.amber.shade700;
      case GroupRank.admin:
        return Colors.blue.shade600;
      case GroupRank.member:
        return Colors.green.shade600;
      case GroupRank.restricted:
        return Colors.orange.shade600;
      case GroupRank.viewer:
        return Colors.grey.shade600;
    }
  }
}

/// メンバー管理画面（メンバー一覧+招待+退会+階級変更のみ: 項目4）
class _MemberManagementPage extends ConsumerStatefulWidget {
  final AppGroup group;
  final GroupMemberRole myRole;
  final List<GroupMemberRole> members;

  const _MemberManagementPage({
    required this.group,
    required this.myRole,
    required this.members,
  });

  @override
  ConsumerState<_MemberManagementPage> createState() =>
      _MemberManagementPageState();
}

class _MemberManagementPageState extends ConsumerState<_MemberManagementPage> {
  /// メンバーリストをStateとして管理（階級変更後の即時反映用）
  late List<GroupMemberRole> _members;

  @override
  void initState() {
    super.initState();
    _members = List.from(widget.members);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('メンバー管理'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // 招待ボタン
          if (widget.myRole.canInvite)
            ListTile(
              leading: const Icon(Icons.person_add),
              title: const Text('新しいメンバーを招待'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _showInviteDialog(context),
            ),
          if (widget.myRole.canInvite) const Divider(),

          // メンバー一覧セクション（項目6: ニックネーム反映）
          Padding(
            padding: const EdgeInsets.only(top: 8, bottom: 8),
            child: Text(
              'メンバー一覧',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          ..._members.map((member) {
            final settings = ref.watch(userSettingsProvider);
            final displayName = member.userId == 'user_001'
                ? (settings.nickname.isEmpty ? 'user_001' : settings.nickname)
                : member.userId;
            return Card(
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: _rankColor(member.rank),
                  child: Text(
                    '${member.rank.level}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                title: Text(displayName),
                subtitle: Text(member.rank.label),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // 階級変更ボタン
                    if (widget.myRole.canModifyRankOf(member))
                      IconButton(
                        icon: const Icon(Icons.edit, size: 18),
                        tooltip: '階級変更',
                        onPressed: () => _showChangeRankDialog(context, member),
                      ),
                    // 退会ボタン
                    if (widget.myRole.canKickMember &&
                        member.userId != widget.myRole.userId)
                      IconButton(
                        icon: const Icon(
                          Icons.person_remove,
                          size: 18,
                          color: Colors.red,
                        ),
                        tooltip: '退会',
                        onPressed: () => _confirmKickMember(context, member),
                      ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// 招待コード表示ダイアログ
  void _showInviteDialog(BuildContext context) {
    final inviteUri = 'ehime-navi://invite/${widget.group.inviteCode}';
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('招待'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '招待コード: ${widget.group.inviteCode}',
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
              child: SizedBox(
                width: 180,
                height: 180,
                child: QrImageView(
                  data: inviteUri,
                  version: QrVersions.auto,
                  size: 180,
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Text(
              'このQRを読み取ってもらうとグループに参加できます',
              style: TextStyle(fontSize: 12),
              textAlign: TextAlign.center,
            ),
          ],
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

  /// メンバー退会確認ダイアログ
  void _confirmKickMember(BuildContext context, GroupMemberRole member) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('確認'),
        content: Text('${member.userId} をグループから退会させますか？'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () async {
              await ref
                  .read(groupServiceProvider)
                  .leaveGroup(
                    userId: member.userId,
                    groupId: widget.group.groupId,
                  );
              setState(() {
                _members.removeWhere((m) => m.userId == member.userId);
              });
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${member.userId} を退会させました')),
                );
              }
            },
            child: const Text('退会させる'),
          ),
        ],
      ),
    );
  }

  /// 階級変更ダイアログ（変更後に即時反映）
  void _showChangeRankDialog(BuildContext context, GroupMemberRole member) {
    final availableRanks = GroupRank.values
        .where((r) => r.level < widget.myRole.rank.level && r.level >= 1)
        .toList();
    GroupRank selectedRank = member.rank;
    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text('${member.userId} の階級変更'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButton<GroupRank>(
                  value: availableRanks.contains(selectedRank)
                      ? selectedRank
                      : availableRanks.first,
                  isExpanded: true,
                  items: availableRanks
                      .map(
                        (rank) => DropdownMenuItem(
                          value: rank,
                          child: Text('${rank.label}（Lv.${rank.level}）'),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => selectedRank = value);
                    }
                  },
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('キャンセル'),
              ),
              FilledButton(
                onPressed: () {
                  // メンバーリストを即時更新
                  setState(() {
                    final idx = _members.indexWhere(
                      (m) => m.userId == member.userId,
                    );
                    if (idx != -1) {
                      _members[idx] = GroupMemberRole(
                        userId: member.userId,
                        groupId: member.groupId,
                        rank: selectedRank,
                      );
                    }
                  });
                  Navigator.pop(context);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        '${member.userId} の階級を「${selectedRank.label}」に変更しました',
                      ),
                    ),
                  );
                },
                child: const Text('変更'),
              ),
            ],
          );
        },
      ),
    );
  }

  /// 階級に応じた色を返す
  Color _rankColor(GroupRank rank) {
    switch (rank) {
      case GroupRank.owner:
        return Colors.amber.shade700;
      case GroupRank.admin:
        return Colors.blue.shade600;
      case GroupRank.member:
        return Colors.green.shade600;
      case GroupRank.restricted:
        return Colors.orange.shade600;
      case GroupRank.viewer:
        return Colors.grey.shade600;
    }
  }
}
