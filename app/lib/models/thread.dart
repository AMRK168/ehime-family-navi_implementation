import '../core/util/date_codec.dart';

/// 申請の状態(スレッド一覧の `submissionStatus`)。
abstract final class ThreadSubmissionStatus {
  static const String received = 'received';
  static const String published = 'published';
  static const String rejected = 'rejected';

  static String labelOf(String status) => switch (status) {
    received => '確認中',
    published => '掲載中',
    rejected => '見送り',
    _ => status,
  };
}

/// 運営とのやりとり(申請1件ごとのスレッド)の一覧の1件(`GET /me/threads`)。本文は含まない。
/// operator_console_spec_v2.md 1.6。
class ThreadSummary {
  const ThreadSummary({
    required this.threadId,
    required this.title,
    required this.submissionStatus,
    this.eventId,
    this.createdAt,
    this.lastMessageAt,
    this.lastOperatorMessageAt,
  });

  /// 申請の ID。
  final String threadId;
  final String title;

  /// [ThreadSubmissionStatus]。
  final String submissionStatus;

  /// 承認して掲載したイベント。承認前・見送りは null。
  final String? eventId;
  final DateTime? createdAt;
  final DateTime? lastMessageAt;

  /// 運営またはシステムの最後のメッセージの日時(未読の判定に使う)。
  final DateTime? lastOperatorMessageAt;

  factory ThreadSummary.fromJson(Map<String, dynamic> json) => ThreadSummary(
    threadId: json['threadId'] as String,
    title: json['title'] as String? ?? '',
    submissionStatus:
        json['submissionStatus'] as String? ?? ThreadSubmissionStatus.received,
    eventId: json['eventId'] as String?,
    createdAt: parseDateTime(json['createdAt']),
    lastMessageAt: parseDateTime(json['lastMessageAt']),
    lastOperatorMessageAt: parseDateTime(json['lastOperatorMessageAt']),
  );
}

/// メッセージの送り手。
abstract final class ThreadMessageFrom {
  /// 申請者・事業者。
  static const String applicant = 'applicant';
  static const String operator = 'operator';

  /// 自動の知らせ。
  static const String system = 'system';
}

/// メッセージの種類。
abstract final class ThreadMessageKind {
  static const String text = 'text';

  /// 変更の申請・相談を送った。
  static const String request = 'request';

  /// 承認・見送り・反映などの知らせ。
  static const String status = 'status';
}

/// スレッドのメッセージ(`GET /threads/{threadId}/messages` の1件)。
class ThreadMessage {
  const ThreadMessage({
    required this.messageId,
    required this.from,
    required this.kind,
    required this.body,
    this.requestId,
    this.createdAt,
    this.mine = false,
  });

  final String messageId;

  /// [ThreadMessageFrom]。
  final String from;

  /// [ThreadMessageKind]。
  final String kind;
  final String body;
  final String? requestId;
  final DateTime? createdAt;

  /// この端末(ゲスト)が送ったか。同じ事業者の別の端末が送ったものは false。
  final bool mine;

  factory ThreadMessage.fromJson(Map<String, dynamic> json) => ThreadMessage(
    messageId: json['messageId'] as String,
    from: json['from'] as String,
    kind: json['kind'] as String? ?? ThreadMessageKind.text,
    body: json['body'] as String? ?? '',
    requestId: json['requestId'] as String?,
    createdAt: parseDateTime(json['createdAt']),
    mine: json['mine'] as bool? ?? false,
  );
}
