import '../../../core/util/open_days.dart';
import '../../../models/event.dart';
import '../../../models/event_recurrence.dart';
import '../../common/format/date_format.dart';
import '../../common/format/recurrence_format.dart';
import '../../common/format/schedule_format.dart';
import '../../settings/attribute_options.dart';

// Instagram の投稿文(キャプション)を作る。画面にもプラグインにも依存しない純粋な関数。
//
// Instagram は他のアプリから投稿文を入れる方法を提供していない(2015年に廃止)。
// そのため、この文章をクリップボードにコピーし、利用者に投稿の説明欄へ貼り付けてもらう。
// 投稿文の URL は押せない(リンクにならない)ため、アプリの URL は入れない(プロジェクトオーナーの判断 2026-12-02)。

/// 投稿の種類。書き出しの一文が変わる。
enum PostKind {
  visited('行ってきた', '行ってきました！'),
  planned('行く予定', '行く予定です！'),
  wish('行ってみたい', '行ってみたい！');

  const PostKind(this.label, this.opening);

  /// 選択チップの表示名。
  final String label;

  /// 投稿文の1行目。
  final String opening;
}

/// ハッシュタグは少なく・関連の強いものだけにする(Instagram は3〜5個程度を勧めている)。
/// アプリ名 / 愛媛のイベント / 市町名 / 親子のお出かけ。
const String kAppHashtag = '#えひめファミリーナビ';
const List<String> _commonHashtags = ['#愛媛イベント', '#子連れお出かけ'];

/// 説明を入れるときの最大文字数(長すぎる投稿文を避ける)。
const int kCaptionDescriptionMax = 120;

/// 市町の識別子 → 表示名(例: `matsuyama` → `松山市`)。
String? municipalityLabelOf(String? slug) {
  if (slug == null) return null;
  for (final o in kMunicipalityOptions) {
    if (o.value == slug) return o.label;
  }
  return null;
}

/// イベントに合うハッシュタグ。イベントが無ければアプリ名と愛媛だけ。
List<String> hashtagsFor(Event? event) {
  if (event == null) return [kAppHashtag, '#愛媛', '#子連れお出かけ'];
  final city = municipalityLabelOf(event.municipality);
  return [
    kAppHashtag,
    _commonHashtags[0],
    if (city != null) '#$city',
    _commonHashtags[1],
  ];
}

/// 投稿文。[includeDescription] が false ならイベントの説明を入れない。
String buildCaption(
  Event event, {
  required PostKind kind,
  bool includeDescription = true,
  DateTime? now,
}) {
  final lines = <String>[kind.opening, event.title];
  // 隔週などの決まりがある掲載は、期間の代わりに決まりと次回の開催日(例: 隔週土曜(次回 12月20日(土)))。
  final next = hasRecurrenceRule(event)
      ? nextOpenDay(event, now ?? DateTime.now())
      : null;
  if (next != null) {
    lines.add(
      '📅 ${recurrenceLabel(event.recurrence)}(次回 ${formatOpenDay(next)})',
    );
  } else if (event.startDate != null || event.endDate != null) {
    final period = formatEventPeriod(
      event.startDate,
      event.endDate,
      startHasTime: event.startHasTime,
      endHasTime: event.endHasTime,
    );
    lines.add('📅 $period');
  }
  final hours = hoursText(event.hours);
  if (hours != null) lines.add('🕒 $hours');
  final place = event.locationName?.trim();
  if (place != null && place.isNotEmpty) lines.add('📍 $place');
  final desc = event.description?.trim();
  if (includeDescription && desc != null && desc.isNotEmpty) {
    lines.add(
      desc.length > kCaptionDescriptionMax
          ? '${desc.substring(0, kCaptionDescriptionMax)}…'
          : desc,
    );
  }
  lines
    ..add('')
    ..add('「えひめファミリーナビ」で見つけたイベントです')
    ..add(hashtagsFor(event).join(' '));
  return lines.join('\n');
}

/// イベントを載せないときの投稿文(ハッシュタグだけ)。
String captionWithoutEvent() => hashtagsFor(null).join(' ');
