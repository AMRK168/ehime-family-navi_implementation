// 行動ログの定義(measurement_spec_v2 2.1)。ここに無い eventType / payload キーは送れない。

/// eventType 一覧。サーバーもこの一覧以外を `VALIDATION_ERROR` で拒否する。
abstract final class AnalyticsEvents {
  static const String appOpen = 'app_open';
  static const String screenView = 'screen_view';
  static const String eventImpression = 'event_impression';
  static const String eventTap = 'event_tap';
  static const String eventDetailView = 'event_detail_view';
  static const String searchPerformed = 'search_performed';
  static const String reservationCreated = 'reservation_created';
  static const String reservationCancelled = 'reservation_cancelled';
  static const String visitRecorded = 'visit_recorded';
  static const String visitCancelled = 'visit_cancelled';
  static const String scheduleOpened = 'schedule_opened';
  static const String submissionStarted = 'submission_started';
  static const String submissionCompleted = 'submission_completed';
  /// 引き継ぎコードで、この端末が事業者のメンバーになった。
  static const String businessLinked = 'business_linked';
  static const String listingEdited = 'listing_edited';
  static const String attributeSet = 'attribute_set';
  static const String lockedPageView = 'locked_page_view';
  static const String altAppLaunch = 'alt_app_launch';
  static const String eventShared = 'event_shared';

  /// 詳細画面から主催者に連絡しようとした(method = phone / website)。
  static const String organizerContact = 'organizer_contact';

  static const Set<String> all = {
    appOpen,
    screenView,
    eventImpression,
    eventTap,
    eventDetailView,
    searchPerformed,
    reservationCreated,
    reservationCancelled,
    visitRecorded,
    visitCancelled,
    scheduleOpened,
    submissionStarted,
    submissionCompleted,
    businessLinked,
    listingEdited,
    attributeSet,
    lockedPageView,
    altAppLaunch,
    eventShared,
    organizerContact,
  };
}

/// payload に入れてよいキー(許可リスト方式)。
/// 氏名・電話・メール・住所など個人情報になりうるキーはここに無いので渡せない。
/// 値は String / num / bool のみ。
abstract final class AnalyticsKeys {
  static const String isColdStart = 'isColdStart';
  static const String screen = 'screen';
  static const String eventId = 'eventId';
  static const String via = 'via';
  static const String method = 'method';
  static const String hasKeyword = 'hasKeyword';
  static const String resultCount = 'resultCount';
  static const String reservedDate = 'reservedDate';
  static const String reservationCount = 'reservationCount';
  static const String hasImage = 'hasImage';
  static const String phonePublishAllowed = 'phonePublishAllowed';
  static const String page = 'page';
  static const String target = 'target';
  static const String ageBand = 'ageBand';
  static const String municipality = 'municipality';
  static const String familyShape = 'familyShape';
  static const String interestCount = 'interestCount';

  /// `alt_app_launch`(instagram): 投稿文にイベントを載せたか。
  static const String withEvent = 'withEvent';

  /// `alt_app_launch`(instagram): 投稿の種類(visited / planned / wish)。
  static const String postKind = 'postKind';

  static const Set<String> allowed = {
    isColdStart,
    screen,
    eventId,
    via,
    method,
    hasKeyword,
    resultCount,
    reservedDate,
    reservationCount,
    hasImage,
    phonePublishAllowed,
    page,
    target,
    ageBand,
    municipality,
    familyShape,
    interestCount,
    withEvent,
    postKind,
  };
}

/// `via`(経由)の値。イベントに触れた経路を全ログに一貫して刻む(Q2 の鍵)。
abstract final class AnalyticsVia {
  static const String recommend = 'recommend';
  static const String keyword = 'keyword';
  static const String map = 'map';
  static const String date = 'date';
  static const String list = 'list';
  static const String homeNew = 'home_new';
  static const String schedule = 'schedule';
  static const String direct = 'direct';

  /// 共有リンクから開いた。
  static const String share = 'share';
}

/// `screen_view` の `screen` に入れる画面ID(screen_spec_v2)。
abstract final class AnalyticsScreens {
  static const String startup = 'S-00';
  static const String home = 'S-01';
  static const String keywordSearch = 'S-02';
  static const String mapSearch = 'S-03';
  static const String recommendSearch = 'S-04';
  static const String dateSearch = 'S-05';
  static const String eventDetail = 'S-06';
  static const String schedule = 'S-07';
  static const String reservationList = 'S-08';
  static const String eventSubmit = 'S-09';
  static const String myListings = 'S-11';
  static const String groupLocked = 'S-12';
  static const String localensLocked = 'S-13';
  static const String settings = 'S-14';
  static const String userAttribute = 'S-15';
}
