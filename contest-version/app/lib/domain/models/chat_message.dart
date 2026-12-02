import 'package:uuid/uuid.dart';

enum MessageStatus { sending, sent, failed }

class ChatMessage {
  final String? messageId;
  final String localId;
  final String groupId;
  final String senderId;
  final String senderName;
  final String content;
  final DateTime timestamp;
  final MessageStatus status;
  final bool isSystemMessage;
  final String? eventId;

  const ChatMessage({
    this.messageId,
    required this.localId,
    required this.groupId,
    required this.senderId,
    required this.senderName,
    required this.content,
    required this.timestamp,
    this.status = MessageStatus.sent,
    this.isSystemMessage = false,
    this.eventId,
  });

  factory ChatMessage.fromJson(Map<String, dynamic> json, String groupId) {
    return ChatMessage(
      messageId: json['message_id'] as String?,
      localId: json['message_id'] as String? ?? const Uuid().v4(),
      groupId: groupId,
      senderId: json['sender_id'] as String? ?? '',
      senderName: json['sender_name'] as String? ?? '',
      content: json['content'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
      status: MessageStatus.sent,
    );
  }

  factory ChatMessage.optimistic({
    required String groupId,
    required String senderId,
    required String senderName,
    required String content,
  }) {
    return ChatMessage(
      messageId: null,
      localId: const Uuid().v4(),
      groupId: groupId,
      senderId: senderId,
      senderName: senderName,
      content: content,
      timestamp: DateTime.now(),
      status: MessageStatus.sending,
    );
  }

  ChatMessage copyWith({
    String? messageId,
    String? localId,
    String? groupId,
    String? senderId,
    String? senderName,
    String? content,
    DateTime? timestamp,
    MessageStatus? status,
    bool? isSystemMessage,
    String? eventId,
  }) {
    return ChatMessage(
      messageId: messageId ?? this.messageId,
      localId: localId ?? this.localId,
      groupId: groupId ?? this.groupId,
      senderId: senderId ?? this.senderId,
      senderName: senderName ?? this.senderName,
      content: content ?? this.content,
      timestamp: timestamp ?? this.timestamp,
      status: status ?? this.status,
      isSystemMessage: isSystemMessage ?? this.isSystemMessage,
      eventId: eventId ?? this.eventId,
    );
  }
}

class SendMessageResponse {
  final String messageId;
  final DateTime timestamp;

  const SendMessageResponse({
    required this.messageId,
    required this.timestamp,
  });

  factory SendMessageResponse.fromJson(Map<String, dynamic> json) {
    return SendMessageResponse(
      messageId: json['message_id'] as String? ?? '',
      timestamp: DateTime.tryParse(json['timestamp'] as String? ?? '') ?? DateTime.now(),
    );
  }
}

class ChatState {
  final List<ChatMessage> messages;
  final bool hasMore;
  final bool isLoadingMore;
  final String? lastMessageId;
  final bool isOffline;

  const ChatState({
    this.messages = const [],
    this.hasMore = true,
    this.isLoadingMore = false,
    this.lastMessageId,
    this.isOffline = false,
  });

  ChatState copyWith({
    List<ChatMessage>? messages,
    bool? hasMore,
    bool? isLoadingMore,
    String? lastMessageId,
    bool? isOffline,
  }) {
    return ChatState(
      messages: messages ?? this.messages,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      lastMessageId: lastMessageId ?? this.lastMessageId,
      isOffline: isOffline ?? this.isOffline,
    );
  }
}
