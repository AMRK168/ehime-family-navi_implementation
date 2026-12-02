import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../domain/models/chat_message.dart';
import '../aws/aws_chat_service.dart';
import 'chat_providers.dart';
import 'checkin_providers.dart';

class ChatNotifier extends FamilyAsyncNotifier<ChatState, String> {
  Timer? _pollingTimer;
  static const _pollInterval = Duration(seconds: 5);
  static const _errorPollInterval = Duration(seconds: 10);

  AwsChatService get _chatService => ref.read(chatServiceProvider);
  String get _currentUserId => ref.read(currentUserIdProvider);

  @override
  Future<ChatState> build(String groupId) async {
    ref.onDispose(() => _pollingTimer?.cancel());

    try {
      final messages = await _chatService.getMessages(groupId);
      final lastId = messages.isNotEmpty ? messages.last.messageId : null;
      _startPolling(groupId);
      return ChatState(
        messages: messages,
        hasMore: messages.length >= 50,
        lastMessageId: lastId,
      );
    } catch (e) {
      // デバッグ: エラー内容を出力
      // ignore: avoid_print
      print('[ChatNotifier] getMessages error for groupId=$groupId: $e');
      return const ChatState(isOffline: true);
    }
  }

  Future<void> sendMessage(String content) async {
    final groupId = arg;
    final currentState = state.valueOrNull ?? const ChatState();

    final optimisticMsg = ChatMessage.optimistic(
      groupId: groupId,
      senderId: _currentUserId,
      senderName: '',
      content: content,
    );

    state = AsyncData(currentState.copyWith(
      messages: [...currentState.messages, optimisticMsg],
    ));

    try {
      final response = await _chatService.sendMessage(groupId, content);
      final confirmedMsg = optimisticMsg.copyWith(
        messageId: response.messageId,
        timestamp: response.timestamp,
        status: MessageStatus.sent,
      );

      final deduped = <String, ChatMessage>{};
      for (final msg in [...currentState.messages, confirmedMsg]) {
        deduped[msg.localId] = msg;
      }

      state = AsyncData(currentState.copyWith(
        messages: deduped.values.toList(),
        lastMessageId: response.messageId,
      ));
    } catch (e) {
      final failedMessages = (state.valueOrNull?.messages ?? [])
          .map((m) => m.localId == optimisticMsg.localId
              ? m.copyWith(status: MessageStatus.failed)
              : m)
          .toList();
      state = AsyncData(currentState.copyWith(messages: failedMessages));
    }
  }

  Future<void> retryMessage(String localId) async {
    final currentState = state.valueOrNull ?? const ChatState();
    final msg = currentState.messages.firstWhere((m) => m.localId == localId);

    final retryingMessages = currentState.messages
        .map((m) => m.localId == localId ? m.copyWith(status: MessageStatus.sending) : m)
        .toList();
    state = AsyncData(currentState.copyWith(messages: retryingMessages));

    try {
      final response = await _chatService.sendMessage(arg, msg.content);
      final confirmedMessages = (state.valueOrNull?.messages ?? [])
          .map((m) => m.localId == localId
              ? m.copyWith(
                  messageId: response.messageId,
                  timestamp: response.timestamp,
                  status: MessageStatus.sent,
                )
              : m)
          .toList();
      state = AsyncData(currentState.copyWith(
        messages: confirmedMessages,
        lastMessageId: response.messageId,
      ));
    } catch (e) {
      final failedMessages = (state.valueOrNull?.messages ?? [])
          .map((m) => m.localId == localId ? m.copyWith(status: MessageStatus.failed) : m)
          .toList();
      state = AsyncData(currentState.copyWith(messages: failedMessages));
    }
  }

  Future<void> loadMore() async {
    final currentState = state.valueOrNull;
    if (currentState == null || !currentState.hasMore || currentState.isLoadingMore) return;

    state = AsyncData(currentState.copyWith(isLoadingMore: true));

    final oldestMessageId = currentState.messages.isNotEmpty
        ? currentState.messages.first.messageId
        : null;
    if (oldestMessageId == null) {
      state = AsyncData(currentState.copyWith(isLoadingMore: false, hasMore: false));
      return;
    }

    try {
      final olderMessages = await _chatService.getMessagesBefore(arg, oldestMessageId);
      state = AsyncData(currentState.copyWith(
        messages: [...olderMessages, ...currentState.messages],
        isLoadingMore: false,
        hasMore: olderMessages.length >= 50,
      ));
    } catch (e) {
      state = AsyncData(currentState.copyWith(isLoadingMore: false));
    }
  }

  Future<void> _syncMessages() async {
    final currentState = state.valueOrNull;
    if (currentState == null) return;

    final lastId = currentState.lastMessageId;
    if (lastId == null) return;

    try {
      final newMessages = await _chatService.getMessagesAfter(arg, lastId);
      if (newMessages.isEmpty) return;

      final existingIds = currentState.messages
          .where((m) => m.messageId != null)
          .map((m) => m.messageId!)
          .toSet();
      final uniqueNew = newMessages.where((m) => !existingIds.contains(m.messageId)).toList();
      if (uniqueNew.isEmpty) return;

      state = AsyncData(currentState.copyWith(
        messages: [...currentState.messages, ...uniqueNew],
        lastMessageId: uniqueNew.last.messageId ?? lastId,
        isOffline: false,
      ));
    } catch (e) {
      _pollingTimer?.cancel();
      _pollingTimer = Timer.periodic(_errorPollInterval, (_) => _syncMessages());
    }
  }

  void _startPolling(String groupId) {
    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(_pollInterval, (_) => _syncMessages());
  }

  void stopPolling() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
  }

  void startPolling() {
    _startPolling(arg);
  }
}
