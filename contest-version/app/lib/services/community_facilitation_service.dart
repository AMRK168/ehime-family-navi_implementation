/// コミュニティ促進ヒント
///
/// グループ内で一定人数以上が同じイベントに「行きたい」を押した場合に
/// 生成される促進メッセージ情報。
/// AIの促進メッセージとしてグループチャットに自然に表示される。
class CommunityFacilitationHint {
  final String eventTitle;
  final int interestedCount;
  final String eventId;

  const CommunityFacilitationHint({
    required this.eventTitle,
    required this.interestedCount,
    required this.eventId,
  });

  /// チャットに表示する促進メッセージ
  String get message =>
      '🎉 $interestedCount人が「$eventTitle」に興味あり！日程を決めますか？';
}

/// コミュニティ促進サービス
///
/// グループメンバーの「行きたい」集計を元に、
/// 閾値（デフォルト3人）を超えたイベントに対してAI促進メッセージを生成する。
/// ポップアップやバナーは使わず、既存のチャットメッセージとして自然に挿入される。
///
/// 現在はクライアントサイドのヒューリスティック実装。
/// 将来的にはサーバーサイド（Lambda）に移行可能。
class CommunityFacilitationService {
  /// 促進メッセージ表示の閾値人数
  static const int threshold = 3;

  /// グループメンバーの「行きたい」状況をチェックし、促進ヒントを返す
  ///
  /// [wantToGoByEvent] イベントIDごとの「行きたい」を押したユーザーIDセット
  /// [groupMemberIds] 対象グループのメンバーIDセット
  /// [eventTitles] イベントIDからタイトルへのマッピング
  ///
  /// 閾値を超えたイベントの促進ヒントリストを返す。
  List<CommunityFacilitationHint> checkForFacilitation({
    required Map<String, Set<String>> wantToGoByEvent,
    required Set<String> groupMemberIds,
    required Map<String, String> eventTitles,
  }) {
    final hints = <CommunityFacilitationHint>[];

    for (final entry in wantToGoByEvent.entries) {
      final eventId = entry.key;
      final interestedUsers = entry.value.intersection(groupMemberIds);

      if (interestedUsers.length >= threshold) {
        final title = eventTitles[eventId] ?? 'イベント';
        hints.add(CommunityFacilitationHint(
          eventTitle: title,
          interestedCount: interestedUsers.length,
          eventId: eventId,
        ));
      }
    }

    return hints;
  }
}
