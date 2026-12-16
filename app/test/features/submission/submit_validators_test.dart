import 'package:ehime_navi_app/features/settings/business_link_sheet.dart';
import 'package:ehime_navi_app/features/submission/picked_image.dart';
import 'package:ehime_navi_app/features/submission/submit_validators.dart';
import 'package:ehime_navi_app/models/event_schedule.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('validatePhone', () {
    test('日本の電話番号形式を通す', () {
      expect(validatePhone('089-123-4567'), isNull);
      expect(validatePhone('09012345678'), isNull);
      expect(validatePhone('+81 89 123 4567'), isNull);
      expect(validatePhone('(089) 123-4567'), isNull);
    });

    test('空・桁不足・文字混じりは弾く', () {
      expect(validatePhone(''), isNotNull);
      expect(validatePhone('   '), isNotNull);
      expect(validatePhone(null), isNotNull);
      expect(validatePhone('123-4567'), isNotNull);
      expect(validatePhone('089-abc-4567'), isNotNull);
      expect(validatePhone('089+123+4567'), isNotNull);
    });
  });

  test('validateWebsiteUrl は空なら通し、http/https の URL だけ認める', () {
    expect(validateWebsiteUrl(null), isNull);
    expect(validateWebsiteUrl('  '), isNull);
    expect(validateWebsiteUrl('https://example.jp/shop'), isNull);
    expect(validateWebsiteUrl(' http://example.jp '), isNull);
    const message = 'http:// か https:// で始まるURLを入力してください';
    for (final bad in ['example.jp', 'ftp://example.jp', 'https://', 'javascript:alert(1)', 'https://u:p@example.jp']) {
      expect(validateWebsiteUrl(bad), message, reason: bad);
    }
  });

  test('validateRequired は空白だけも不可', () {
    expect(validateRequired('  ', '場所'), '場所を入力してください');
    expect(validateRequired('松山城', '場所'), isNull);
  });

  group('引き継ぎコード', () {
    test('normalizeLinkCode は前後の空白を除いて大文字にする', () {
      expect(normalizeLinkCode('  link-ab12-cd34 \n'), 'LINK-AB12-CD34');
    });

    test('looksLikeLinkCode はゆるく形式を見る', () {
      expect(looksLikeLinkCode('LINK-AB12-CD34'), isTrue);
      expect(looksLikeLinkCode('LINK-ABCD'), isTrue);
      expect(looksLikeLinkCode('ABCD-1234'), isFalse);
      expect(looksLikeLinkCode('LINK-'), isFalse);
      expect(looksLikeLinkCode(''), isFalse);
    });
  });

  group('validateSlots(サーバーと同じ規則)', () {
    const morning = TimeSlot(open: '10:00', close: '12:00');
    const afternoon = TimeSlot(open: '13:00', close: '16:00');

    test('2つまで・重ならなければ通す', () {
      expect(validateSlots(const []), isNull);
      expect(validateSlots(const [morning, afternoon]), isNull);
      expect(validateSlots(const [afternoon, morning]), isNull, reason: '順不同');
    });

    test('終了が開始以前・重なり・3つ以上は弾く', () {
      expect(
        validateSlots(const [TimeSlot(open: '17:00', close: '10:00')]),
        '終了時刻は開始時刻より後にしてください',
      );
      expect(
        validateSlots(const [TimeSlot(open: '10:00', close: '10:00')]),
        isNotNull,
      );
      expect(
        validateSlots(const [morning, TimeSlot(open: '11:30', close: '14:00')]),
        '時間帯が重なっています',
      );
      expect(
        validateSlots(const [
          morning,
          afternoon,
          TimeSlot(open: '17:00', close: '18:00'),
        ]),
        isNotNull,
      );
    });
  });

  test('validateDateOrder は終了日が開始日より前なら弾く', () {
    expect(validateDateOrder(DateTime(2026, 12, 5), DateTime(2026, 12, 4)), isNotNull);
    expect(validateDateOrder(DateTime(2026, 12, 5), DateTime(2026, 12, 5)), isNull);
    expect(validateDateOrder(DateTime(2026, 12, 5), null), isNull);
  });

  test('contentTypeOfFileName は jpeg/png/webp だけ許可する', () {
    expect(contentTypeOfFileName('a.JPG'), 'image/jpeg');
    expect(contentTypeOfFileName('a.jpeg'), 'image/jpeg');
    expect(contentTypeOfFileName('a.png'), 'image/png');
    expect(contentTypeOfFileName('a.webp'), 'image/webp');
    expect(contentTypeOfFileName('a.gif'), isNull);
    expect(contentTypeOfFileName('noext'), isNull);
  });
}
