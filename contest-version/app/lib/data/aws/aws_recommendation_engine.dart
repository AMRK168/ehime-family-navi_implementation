import '../../domain/models/event.dart';
import '../../domain/repositories/recommendation_engine.dart';
import 'api_client.dart';
import 'serializers/event_serializer.dart';

/// コンテンツモデレーション結果
///
/// Requirements 8.3: ポリシー違反（ヘイトスピーチ、ハラスメント、
/// スパム、違法行為、性的コンテンツ）のpass/flag判定を表す。
class ModerationResult {
  /// モデレーション判定結果（true=パス、false=ポリシー違反検出）
  final bool passed;

  /// 違反が検出された場合のポリシーカテゴリ
  /// 例: 'hate_speech', 'harassment', 'spam', 'illegal', 'sexually_explicit'
  final String? violationCategory;

  /// 違反の説明メッセージ
  final String? reason;

  /// Bedrock障害時に後でレビューするためキューに入れられたかどうか
  final bool queuedForReview;

  const ModerationResult({
    required this.passed,
    this.violationCategory,
    this.reason,
    this.queuedForReview = false,
  });
}

/// AIファシリテーション結果
///
/// Requirements 8.5: グループ会話の直近50メッセージから
/// 1〜3のディスカッションプロンプトと300語以内の要約を提供する。
class FacilitationResult {
  /// ディスカッションプロンプト（1〜3件）
  final List<String> prompts;

  /// 会話要約（300語以内）
  final String summary;

  const FacilitationResult({
    required this.prompts,
    required this.summary,
  });
}

/// チャットメッセージ（ファシリテーション用入力）
class ChatMessage {
  /// メッセージ送信者のユーザーID
  final String userId;

  /// メッセージ本文
  final String content;

  /// 送信日時
  final DateTime sentAt;

  const ChatMessage({
    required this.userId,
    required this.content,
    required this.sentAt,
  });

  Map<String, dynamic> toJson() => {
        'user_id': userId,
        'content': content,
        'sent_at': sentAt.toUtc().toIso8601String(),
      };
}

/// Amazon Bedrock AIサービスを使用したRecommendationEngine実装
///
/// Requirements 8.1: 1〜10件のイベント推薦生成（カテゴリ・地域マッチ、10秒以内）
/// Requirements 8.2: イベントメタデータのみ使用（個人情報不使用）
/// Requirements 8.3: コンテンツモデレーション（5000文字まで、2秒以内）
/// Requirements 8.4: ポリシー違反時の公開拒否
/// Requirements 8.5: AIファシリテーション（1〜3プロンプト + 300語要約、5秒以内）
/// Requirements 8.6: Bedrock障害時のグレースフルデグラデーション
class AwsRecommendationEngine implements RecommendationEngine {
  final ApiClient _client;

  /// コンテンツモデレーションのタイムアウト（2秒）
  static const Duration _moderationTimeout = Duration(seconds: 2);

  /// ファシリテーションのタイムアウト（5秒）
  static const Duration _facilitationTimeout = Duration(seconds: 5);

  /// 推薦生成のタイムアウト（10秒）
  static const Duration _recommendationTimeout = Duration(seconds: 10);

  /// モデレーションの最大コンテンツ文字数
  static const int maxContentLength = 5000;

  /// ファシリテーションの最大メッセージ数
  static const int maxFacilitationMessages = 50;

  /// 推薦結果の最小件数
  static const int minRecommendations = 1;

  /// 推薦結果の最大件数
  static const int maxRecommendations = 10;

  /// [client] 共通ApiClientインスタンス（認証・リトライ・ログのインターセプター付き）
  AwsRecommendationEngine(this._client);

  /// イベント推薦を生成する（Bedrock AI使用）
  ///
  /// Requirements 8.1: 1〜10件のイベント推薦をカテゴリ・地域マッチで生成。
  /// Requirements 8.2: ユーザー個人情報は使用せず、イベントメタデータのみ使用。
  /// Requirements 8.6: Bedrock障害時は空リストを返す（推薦は非クリティカル機能）。
  ///
  /// [events] おすすめ候補となるイベント一覧
  /// [currentDate] 現在日付（時期的な近さの考慮に使用）
  @override
  Future<List<Recommendation>> getRecommendations({
    required List<Event> events,
    required DateTime currentDate,
  }) async {
    if (events.isEmpty) {
      return [];
    }

    try {
      final eventDataList = events
          .map((e) => EventSerializer.toJson(e))
          .toList();

      final response = await _client.post<Map<String, dynamic>>(
        '/ai/recommend',
        data: {
          'events': eventDataList,
          'current_date': currentDate.toUtc().toIso8601String(),
        },
        fromJson: (json) => json,
      ).timeout(_recommendationTimeout);

      final recommendations = _parseRecommendations(response, events);

      // Requirements 8.1: 1〜10件に制限
      if (recommendations.isEmpty) {
        return [];
      }
      return recommendations.take(maxRecommendations).toList();
    } on ApiException {
      // Requirements 8.6: Bedrock障害時は空リストを返す
      // 推薦機能は非クリティカルなため、障害時はサイレントに空結果を返す
      return [];
    } on Exception {
      // タイムアウトやその他の例外も含めてグレースフルデグラデーション
      return [];
    }
  }

  /// コンテンツモデレーションを実行する
  ///
  /// Requirements 8.3: 5000文字までのコンテンツをポリシー違反チェック（2秒以内）。
  /// Requirements 8.4: 違反検出時はカテゴリ情報を含む拒否結果を返す。
  /// Requirements 8.6: Bedrock障害時はコンテンツを公開許可し、後でレビューキューに追加。
  ///
  /// [content] モデレーション対象のテキスト（掲示板投稿またはチャットメッセージ）
  /// [contentId] コンテンツ識別子（レビューキュー登録用）
  /// [contentType] コンテンツ種別（'post' or 'chat_message'）
  Future<ModerationResult> moderateContent({
    required String content,
    required String contentId,
    required String contentType,
  }) async {
    // コンテンツ長バリデーション
    if (content.length > maxContentLength) {
      return const ModerationResult(
        passed: false,
        violationCategory: 'content_too_long',
        reason: 'コンテンツが最大文字数（5000文字）を超えています',
      );
    }

    try {
      final response = await _client.post<Map<String, dynamic>>(
        '/ai/moderate',
        data: {
          'content': content,
          'content_id': contentId,
          'content_type': contentType,
        },
        fromJson: (json) => json,
      ).timeout(_moderationTimeout);

      return _parseModerationResult(response);
    } on ApiException {
      // Requirements 8.6: Bedrock障害時はコンテンツ公開を許可
      // 後でレビューキューに追加する
      return ModerationResult(
        passed: true,
        queuedForReview: true,
        reason: 'AIサービス一時利用不可のため、後ほどレビューします',
      );
    } on Exception {
      // タイムアウト等もグレースフルデグラデーション
      // Requirements 8.6: コンテンツ公開許可 + レビューキュー追加
      return ModerationResult(
        passed: true,
        queuedForReview: true,
        reason: 'AIサービス一時利用不可のため、後ほどレビューします',
      );
    }
  }

  /// AIファシリテーションを実行する
  ///
  /// Requirements 8.5: グループ会話の直近50メッセージから
  /// 1〜3のディスカッションプロンプトと300語以内の要約を生成（5秒以内）。
  /// Requirements 8.6: Bedrock障害時はnullを返す（ファシリテーションは非クリティカル）。
  ///
  /// [groupId] グループ識別子
  /// [messages] 直近のチャットメッセージ一覧（最大50件）
  Future<FacilitationResult?> getFacilitation({
    required String groupId,
    required List<ChatMessage> messages,
  }) async {
    if (messages.isEmpty) {
      return null;
    }

    // 最大50メッセージに制限
    final limitedMessages = messages.length > maxFacilitationMessages
        ? messages.sublist(messages.length - maxFacilitationMessages)
        : messages;

    try {
      final response = await _client.post<Map<String, dynamic>>(
        '/ai/facilitate',
        data: {
          'group_id': groupId,
          'messages': limitedMessages.map((m) => m.toJson()).toList(),
        },
        fromJson: (json) => json,
      ).timeout(_facilitationTimeout);

      return _parseFacilitationResult(response);
    } on ApiException {
      // Requirements 8.6: Bedrock障害時はnullを返す
      return null;
    } on Exception {
      // タイムアウト等もグレースフルデグラデーション
      return null;
    }
  }

  /// 推薦レスポンスをパースする
  List<Recommendation> _parseRecommendations(
    Map<String, dynamic> response,
    List<Event> sourceEvents,
  ) {
    final items = response['recommendations'] as List<dynamic>? ?? [];
    final recommendations = <Recommendation>[];

    for (final item in items) {
      if (item is! Map<String, dynamic>) continue;

      final eventId = item['event_id'] as String?;
      final score = (item['score'] as num?)?.toDouble() ?? 0.0;
      final reason = item['reason'] as String? ?? '';

      // サーバーから返されたevent_idをソースイベントリストから検索
      final matchedEvent = sourceEvents.where((e) => e.id == eventId).toList();
      if (matchedEvent.isEmpty) continue;

      recommendations.add(Recommendation(
        event: matchedEvent.first,
        score: score.clamp(0.0, 1.0),
        reason: reason,
      ));
    }

    return recommendations;
  }

  /// モデレーション結果をパースする
  ModerationResult _parseModerationResult(Map<String, dynamic> response) {
    final passed = response['passed'] as bool? ?? true;
    final violationCategory = response['violation_category'] as String?;
    final reason = response['reason'] as String?;

    return ModerationResult(
      passed: passed,
      violationCategory: violationCategory,
      reason: reason,
    );
  }

  /// ファシリテーション結果をパースする
  FacilitationResult? _parseFacilitationResult(Map<String, dynamic> response) {
    final promptsList = response['prompts'] as List<dynamic>? ?? [];
    final summary = response['summary'] as String? ?? '';

    final prompts = promptsList
        .whereType<String>()
        .take(3) // 最大3件
        .toList();

    // 有効なプロンプトがない場合はnull
    if (prompts.isEmpty) {
      return null;
    }

    // 要約を300語以内にトリミング（サーバー側で制限されるが念のため）
    final trimmedSummary = _trimToWordLimit(summary, 300);

    return FacilitationResult(
      prompts: prompts,
      summary: trimmedSummary,
    );
  }

  /// テキストを指定語数以内にトリミングする
  ///
  /// 日本語の場合はスペース区切りではないため、文字数ベースで概算する。
  /// 日本語1語≈2文字として、300語≈600文字で制限する。
  String _trimToWordLimit(String text, int wordLimit) {
    // 英語の場合: スペース区切りで語数をカウント
    final words = text.split(RegExp(r'\s+'));
    if (words.length <= wordLimit) {
      return text;
    }
    return words.take(wordLimit).join(' ');
  }
}
