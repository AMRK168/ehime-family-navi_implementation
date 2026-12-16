import 'package:ehime_navi_app/models/event.dart';
import 'package:ehime_navi_app/models/event_recurrence.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:ehime_navi_app/models/event_submission.dart';
import 'package:ehime_navi_app/models/listing_request.dart';
import 'package:ehime_navi_app/models/price_band.dart';
import 'package:ehime_navi_app/models/reservation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ownerJson = <String, dynamic>{
    'eventId': 'evt_1',
    'title': '朝市',
    'source': 'user_submitted',
    'startDate': '2026-12-05',
    'endDate': '2026-12-13',
    'priceBand': 'upTo1000',
    'hours': {
      'mode': 'weekly',
      'days': {
        'sun': [
          {'open': '09:00', 'close': '18:00'},
        ],
        'mon': <Object>[],
        'tue': [
          {'open': '10:00', 'close': '17:00'},
        ],
        'wed': [
          {'open': '10:00', 'close': '17:00'},
        ],
        'thu': [
          {'open': '10:00', 'close': '17:00'},
        ],
        'fri': [
          {'open': '10:00', 'close': '17:00'},
        ],
        'sat': [
          {'open': '09:00', 'close': '12:00'},
          {'open': '13:00', 'close': '18:00'},
        ],
      },
    },
    'closedDates': ['2026-12-08'],
    'hoursNote': '最終受付は16:30',
    'submissionStatus': 'published',
    'approvedAt': '2026-12-01T03:00:00.000Z',
    'expiresAt': '2027-03-01',
    'expired': false,
  };

  test('Event: 新しい項目を読み、toJson → fromJson で同じに戻る', () {
    final e = Event.fromJson(ownerJson);
    expect(e.priceBand, PriceBand.upTo1000);
    expect(e.hours.mode, HoursMode.weekly);
    expect(e.hours.slotsOn(DateTime(2026, 12, 7)), isEmpty, reason: '月曜は休み');
    expect(e.hours.slotsOn(DateTime(2026, 12, 5)), hasLength(2));
    expect(e.closedDates, [DateTime(2026, 12, 8)]);
    expect(e.hoursNote, '最終受付は16:30');
    expect(e.expiresAt, DateTime(2027, 3, 1));
    expect(e.approvedAt, DateTime.utc(2026, 12, 1, 3));
    expect(e.startHasTime, isFalse, reason: '申請のイベントは日付だけ');

    final again = Event.fromJson(e.toJson());
    expect(again.toJson(), e.toJson());
    expect(e.toJson()['startDate'], '2026-12-05');
    expect(e.toJson()['hours'], ownerJson['hours']);
    expect(e.toJson()['closedDates'], ['2026-12-08']);
  });

  test('Event: 新しい項目が無い・壊れていても既定値(料金不明・時間未定)', () {
    final e = Event.fromJson({
      'eventId': 'evt_2',
      'title': 'AI',
      'source': 'ai_collected',
      'hours': 'broken',
    });
    expect(e.priceBand, PriceBand.unknown);
    expect(e.hours.isUnknown, isTrue);
    expect(e.closedDates, isEmpty);
    expect(e.expired, isFalse);
    expect(PriceBand.labelOf(e.priceBand), '料金不明');
  });

  test('PriceBand の表示名と申請で選べる帯', () {
    expect(PriceBand.submittable, ['free', 'upTo1000', 'upTo3000', 'over3000']);
    expect(PriceBand.labelOf('free'), '体験無料');
    expect(PriceBand.labelOf('upTo1000'), '〜1,000円');
    expect(PriceBand.labelOf('upTo3000'), '〜3,000円');
    expect(PriceBand.labelOf('over3000'), '3,000円〜');
  });

  test('Reservation.dayClosed', () {
    final r = Reservation.fromJson({
      'reservationId': 'r1',
      'eventId': 'e1',
      'reservedDate': '2026-12-08',
      'status': 'active',
      'dayClosed': true,
    });
    expect(r.dayClosed, isTrue);
    expect(Reservation.fromJson(r.toJson()).dayClosed, isTrue);
  });

  test('SchedulePatch は指定した項目だけ送る', () {
    expect(const SchedulePatch().isEmpty, isTrue);
    expect(SchedulePatch(endDate: DateTime(2026, 12, 10)).toJson(), {
      'endDate': '2026-12-10',
    });
    expect(
      const SchedulePatch(hours: EventHours.unknown(), closedDates: []).toJson(),
      {
        'hours': {'mode': 'unknown'},
        'closedDates': <String>[],
      },
    );
    const withRule = SchedulePatch(recurrence: EventRecurrence.biweekly(['sat']));
    expect(withRule.isEmpty, isFalse);
    expect(withRule.toJson(), {
      'recurrence': {
        'type': 'biweekly',
        'weekdays': ['sat'],
      },
    });
  });

  test('ListingChanges は reservationRequired を送れる', () {
    expect(const ListingChanges(reservationRequired: false).toJson(), {
      'reservationRequired': false,
    });
  });

  test('ListingChanges: websiteUrl は変えるときだけ送り、clearWebsite なら null を送る', () {
    expect(const ListingChanges().isEmpty, isTrue);
    expect(const ListingChanges(websiteUrl: 'https://example.jp').toJson(), {
      'websiteUrl': 'https://example.jp',
    });
    const clear = ListingChanges(websiteUrl: 'https://example.jp', clearWebsite: true);
    expect(clear.toJson(), {'websiteUrl': null});
    expect(clear.isEmpty, isFalse);
  });

  test('Event / EventDraft の websiteUrl', () {
    final e = Event.fromJson({
      'eventId': 'e',
      'title': 't',
      'source': 'ai_collected',
      'websiteUrl': 'https://example.jp',
      'contactPhone': '089-000-0000',
    });
    expect(e.websiteUrl, 'https://example.jp');
    expect(e.contactPhone, '089-000-0000');
    expect(Event.fromJson(e.toJson()).websiteUrl, 'https://example.jp');
    expect(Event.fromJson({'eventId': 'e', 'title': 't', 'websiteUrl': null}).websiteUrl, isNull);

    EventDraft draft(String? url) => EventDraft(
      title: 't',
      startDate: DateTime(2026, 12, 5),
      locationName: 'l',
      description: 'd',
      priceBand: PriceBand.free,
      reservationRequired: false,
      websiteUrl: url,
    );
    expect(draft(null).toJson().containsKey('websiteUrl'), isFalse);
    expect(draft('  ').toJson().containsKey('websiteUrl'), isFalse);
    expect(draft(' https://example.jp ').withImageKey('k').toJson()['websiteUrl'], 'https://example.jp');
  });

  test('ListingRequest を読み、スレッドの ID(無ければ null)を持つ', () {
    final r = ListingRequest.fromJson({
      'requestId': 'req_1',
      'eventId': 'e1',
      'type': 'change',
      'changes': {'title': '新しい名前'},
      'message': null,
      'status': 'open',
      'createdAt': '2026-12-03T00:00:00.000Z',
      'resolvedAt': null,
      'operatorNote': null,
      'threadId': 'sub_1',
    });
    expect(r.changes, {'title': '新しい名前'});
    expect(r.status, 'open');
    expect(r.threadId, 'sub_1');
    expect(
      ListingRequest.fromJson({'requestId': 'r', 'eventId': 'e', 'threadId': null}).threadId,
      isNull,
    );
    // 以前の相談(古いデータ)も読める。
    final old = ListingRequest.fromJson({
      'requestId': 'r0',
      'eventId': 'e',
      'type': 'consult',
      'message': '駐車場はありますか',
    });
    expect(old.type, ListingRequestType.consult);
    expect(old.message, '駐車場はありますか');
  });
}
