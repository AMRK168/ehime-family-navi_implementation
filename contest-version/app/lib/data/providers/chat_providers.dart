/// グループチャット・投票関連のProvider・モデル
library;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../aws/aws_chat_service.dart';
import '../../domain/models/chat_message.dart';
import 'chat_notifier.dart';
import 'aws_service_providers.dart';

// ===== 投票データモデル =====

/// 投票データモデル（グループ別で管理）
class PollData {
  final String id;
  final String groupId;
  final String creatorId;
  final String question;
  final List<String> options;
  final List<int> votes;
  final Set<String> votedUserIds;
  bool isOpen;

  PollData({
    required this.id,
    required this.groupId,
    required this.creatorId,
    required this.question,
    required this.options,
    required this.votes,
    required this.votedUserIds,
    required this.isOpen,
  });

  PollData copyWith({
    String? id,
    String? groupId,
    String? creatorId,
    String? question,
    List<String>? options,
    List<int>? votes,
    Set<String>? votedUserIds,
    bool? isOpen,
  }) {
    return PollData(
      id: id ?? this.id,
      groupId: groupId ?? this.groupId,
      creatorId: creatorId ?? this.creatorId,
      question: question ?? this.question,
      options: options ?? this.options,
      votes: votes ?? this.votes,
      votedUserIds: votedUserIds ?? this.votedUserIds,
      isOpen: isOpen ?? this.isOpen,
    );
  }
}

/// メッセージデータモデル（グループ別で管理）
class MessageData {
  final String sender;
  final String text;
  final DateTime timestamp;
  final bool isSystemMessage;
  final String? eventId;

  const MessageData({
    required this.sender,
    required this.text,
    required this.timestamp,
    this.isSystemMessage = false,
    this.eventId,
  });
}

// ===== Providers =====

/// グループ別投票データを管理するProvider
final groupPollsProvider =
    StateProvider<Map<String, List<PollData>>>((ref) {
  return {
    'grp_001': [
      PollData(
        id: 'poll_001',
        groupId: 'grp_001',
        creatorId: 'user_001',
        question: '夏のレクリエーション行き先',
        options: ['しまなみ海道サイクリング', '道後温泉', 'とべ動物園'],
        votes: [5, 3, 7],
        votedUserIds: {},
        isOpen: true,
      ),
    ],
  };
});

/// グループ別メッセージデータを管理するProvider
final groupMessagesProvider =
    StateProvider<Map<String, List<MessageData>>>((ref) {
  return {
    'grp_001': [
      MessageData(
        sender: 'お母さん',
        text: '週末どこか行きたいね！',
        timestamp: DateTime(2026, 7, 10, 18, 30),
      ),
      MessageData(
        sender: 'お父さん',
        text: 'とべ動物園はどう？太郎も喜ぶと思う',
        timestamp: DateTime(2026, 7, 10, 18, 35),
      ),
      MessageData(
        sender: 'システム',
        text: '週末は晴れの予報です。アウトドアスポットが楽しめそうですね。',
        timestamp: DateTime(2026, 7, 10, 18, 36),
        isSystemMessage: true,
      ),
    ],
  };
});

/// グループリスト変更通知用カウンタ
final groupListRevisionProvider = StateProvider<int>((ref) => 0);

/// ChatServiceのプロバイダー
final chatServiceProvider = Provider<AwsChatService>((ref) {
  final apiClient = ref.read(apiClientProvider);
  return AwsChatService(apiClient);
});

/// グループ別チャット状態のファミリープロバイダー
final chatNotifierProvider =
    AsyncNotifierProvider.family<ChatNotifier, ChatState, String>(
  ChatNotifier.new,
);
