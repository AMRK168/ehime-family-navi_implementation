import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../data/providers/app_providers.dart';
import '../../domain/models/event.dart';
import '../../domain/models/group.dart';
import '../bulletin/event_detail_screen.dart';

/// ファミリーチャット画面
/// GeneralGroupScreenと同じくTabBar（チャット/投票）形式で表示する。
/// AIの存在はUIに明示しない。
class FamilyChatScreen extends ConsumerStatefulWidget {
  final AppGroup group;

  const FamilyChatScreen({super.key, required this.group});

  @override
  ConsumerState<FamilyChatScreen> createState() => _FamilyChatScreenState();
}

class _FamilyChatScreenState extends ConsumerState<FamilyChatScreen>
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
          // 項目8: 3点リーダー（PopupMenuButton）に変更
          PopupMenuButton<String>(
            onSelected: (value) {
              if (value == 'settings') _navigateToFamilySettings(context);
            },
            itemBuilder: (_) => [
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
            _FamilyChatView(group: widget.group),
            // 投票タブ
            _FamilyPollView(group: widget.group),
          ],
        ),
      ),
    );
  }

  /// ファミリー設定画面へ遷移する
  void _navigateToFamilySettings(BuildContext context) {
    Navigator.of(context)
        .push(
          MaterialPageRoute(
            builder: (_) => _FamilySettingsPage(group: widget.group),
          ),
        )
        .then((_) {
          // 設定画面から戻った時にAppBarのグループ名等を再描画
          setState(() {});
        });
  }
}

/// ファミリーチャットタブ: Providerからメッセージを読み書きする
class _FamilyChatView extends ConsumerStatefulWidget {
  final AppGroup group;

  const _FamilyChatView({required this.group});

  @override
  ConsumerState<_FamilyChatView> createState() => _FamilyChatViewState();
}

class _FamilyChatViewState extends ConsumerState<_FamilyChatView> {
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
        // 入力エリア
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
    // イベント共有メッセージの場合はカードブロックで表示
    if (msg.eventId != null) {
      return _buildEventShareCard(context, msg);
    }

    if (msg.isSystemMessage) {
      // システムメッセージ: バッジ風表示（予約=緑バッジ、共有=青バッジ、その他=グレー）
      final isReservation = msg.text.contains('予約しました');
      final isShare = msg.text.contains('共有しました');
      final isEventMessage = isReservation || isShare;

      // バッジの色設定
      Color badgeColor;
      Color textColor;
      IconData badgeIcon;
      if (isReservation) {
        badgeColor = const Color(0xFF4CAF50);
        textColor = Colors.white;
        badgeIcon = Icons.event_available;
      } else if (isShare) {
        badgeColor = const Color(0xFF2196F3);
        textColor = Colors.white;
        badgeIcon = Icons.share;
      } else {
        badgeColor = Colors.grey.shade200;
        textColor = Colors.grey.shade700;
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
                Icon(badgeIcon, size: 16, color: textColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    msg.text,
                    style: TextStyle(
                      fontSize: 13,
                      color: textColor,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (isEventMessage) ...[
                  const SizedBox(width: 4),
                  Icon(Icons.chevron_right, size: 16, color: textColor),
                ],
              ],
            ),
          ),
        ),
      );

      // イベント関連メッセージならタップ可能にする
      if (isEventMessage) {
        return GestureDetector(
          onTap: () => _navigateToEventFromMessage(context, msg.text),
          child: bubble,
        );
      }
      return bubble;
    }

    // モック: 現在のユーザーは「お父さん」
    final isMe = msg.sender == 'お父さん';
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
                child: Text(
                  msg.sender,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.grey.shade600,
                  ),
                ),
              ),
            Text(
              msg.text,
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

  /// メッセージ送信処理（Providerを更新）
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
}

/// ファミリー投票タブ: Providerから投票データを読み書きする
class _FamilyPollView extends ConsumerStatefulWidget {
  final AppGroup group;

  const _FamilyPollView({required this.group});

  @override
  ConsumerState<_FamilyPollView> createState() => _FamilyPollViewState();
}

class _FamilyPollViewState extends ConsumerState<_FamilyPollView> {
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
        // 新しい投票を作成ボタン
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
                      padding: const EdgeInsets.only(bottom: 6),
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
                                  fontSize: 11,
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
            if (!poll.isOpen || hasVoted)
              ...poll.options.asMap().entries.map((entry) {
                final idx = entry.key;
                final label = entry.value;
                final votes = poll.votes[idx];
                final percentage = totalVotes > 0
                    ? (votes / totalVotes * 100)
                    : 0.0;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 6),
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
                              fontSize: 11,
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
                // 投票を締め切るボタン（作成者のみ）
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

  /// 投票作成ダイアログ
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
          builder: (context, setDialogState) {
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
                    // 選択肢入力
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
                    // 選択肢追加ボタン（最大5個）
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
                    // エラーメッセージ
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
                  onPressed: () => Navigator.pop(context),
                  child: const Text('キャンセル'),
                ),
                FilledButton(
                  onPressed: () {
                    final question = questionController.text.trim();
                    final options = optionControllers
                        .map((c) => c.text.trim())
                        .where((t) => t.isNotEmpty)
                        .toList();

                    // バリデーション
                    if (question.isEmpty) {
                      setDialogState(() {
                        errorText = '質問を入力してください';
                      });
                      return;
                    }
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

                    Navigator.pop(context);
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

/// ファミリー設定画面
/// グループ名変更、メンバー一覧、グループ削除を含む
class _FamilySettingsPage extends ConsumerWidget {
  final AppGroup group;

  const _FamilySettingsPage({required this.group});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // グループ名変更を即時反映するためrevisionを監視
    ref.watch(groupListRevisionProvider);
    final groupService = ref.watch(groupServiceProvider);
    final currentGroupName =
        groupService.allGroups
            .where((g) => g.groupId == group.groupId)
            .map((g) => g.name)
            .firstOrNull ??
        group.name;

    return Scaffold(
      appBar: AppBar(title: const Text('ファミリー設定'), centerTitle: true),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // グループ情報カード
          Card(
            color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  const Icon(
                    Icons.family_restroom,
                    color: Colors.orange,
                    size: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('ファミリーグループ', style: TextStyle(fontSize: 12)),
                        Text(
                          currentGroupName,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // グループ名変更タイル
          ListTile(
            leading: const Icon(Icons.edit),
            title: const Text('グループ名変更'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showRenameDialog(context, ref),
          ),
          const Divider(),

          // メンバー一覧セクション（項目3: 削除ボタン追加）
          Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 8),
            child: Text(
              'メンバー一覧',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
          ),
          ...group.memberIds.map((memberId) {
            // 項目6: ニックネーム反映（自分のIDならニックネームを表示）
            final settings = ref.watch(userSettingsProvider);
            final displayName = memberId == 'user_001'
                ? (settings.nickname.isEmpty ? 'user_001' : settings.nickname)
                : memberId;
            return Card(
              margin: const EdgeInsets.only(bottom: 4),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: Colors.orange.shade100,
                  child: const Icon(Icons.person, color: Colors.orange),
                ),
                title: Text(displayName),
                subtitle: Text('${group.memberIds.length}人のメンバー'),
                // 項目3: 作成者（先頭メンバー）以外に削除ボタンを表示
                trailing: memberId != group.memberIds.first
                    ? IconButton(
                        icon: const Icon(
                          Icons.remove_circle,
                          color: Colors.red,
                          size: 20,
                        ),
                        tooltip: 'メンバーを削除',
                        onPressed: () =>
                            _showRemoveMemberDialog(context, ref, memberId),
                      )
                    : null,
              ),
            );
          }),

          // グループ削除ボタン
          const Divider(height: 32),
          ListTile(
            leading: const Icon(Icons.delete_forever, color: Colors.red),
            title: const Text('グループを削除', style: TextStyle(color: Colors.red)),
            subtitle: const Text('グループを完全に削除します'),
            onTap: () => _showDeleteConfirmation(context, ref),
          ),
        ],
      ),
    );
  }

  /// メンバー削除確認ダイアログ（項目3）
  void _showRemoveMemberDialog(
    BuildContext context,
    WidgetRef ref,
    String memberId,
  ) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('メンバーを削除'),
        content: Text('$memberId をグループから削除しますか？'),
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
                  .leaveGroup(userId: memberId, groupId: group.groupId);
              // グループリスト変更通知
              ref.read(groupListRevisionProvider.notifier).state++;
              if (context.mounted) {
                Navigator.pop(context);
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('$memberId を削除しました')));
              }
            },
            child: const Text('削除する'),
          ),
        ],
      ),
    );
  }

  /// グループ名変更ダイアログ
  void _showRenameDialog(BuildContext context, WidgetRef ref) {
    final controller = TextEditingController(text: group.name);
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('グループ名を変更'),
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
              if (newName.isNotEmpty) {
                try {
                  await ref
                      .read(groupServiceProvider)
                      .renameGroup(group.groupId, newName);
                } catch (_) {
                  // APIエラー時もローカルキャッシュは更新済み（renameGroup内で処理）
                }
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
            child: const Text('変更'),
          ),
        ],
      ),
    );
  }

  /// グループ削除確認ダイアログ
  void _showDeleteConfirmation(BuildContext context, WidgetRef ref) {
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
              await ref.read(groupServiceProvider).deleteGroup(group.groupId);
              // グループリスト変更通知
              ref.read(groupListRevisionProvider.notifier).state++;
              if (context.mounted) {
                Navigator.pop(context); // ダイアログ
                Navigator.pop(context); // 設定画面
                Navigator.pop(context); // チャット画面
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
}
