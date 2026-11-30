import 'package:ehime_navi_app/features/submission/code_register_sheet.dart';
import 'package:ehime_navi_app/features/submission/picked_image.dart';
import 'package:ehime_navi_app/features/submission/submit_validators.dart';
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

  test('validateRequired は空白だけも不可', () {
    expect(validateRequired('  ', '場所'), '場所を入力してください');
    expect(validateRequired('松山城', '場所'), isNull);
  });

  group('掲載者コード', () {
    test('normalizeListerCode は前後の空白を除いて大文字にする', () {
      expect(normalizeListerCode('  lister-ab12-cd34 \n'), 'LISTER-AB12-CD34');
    });

    test('looksLikeListerCode はゆるく形式を見る', () {
      expect(looksLikeListerCode('LISTER-AB12-CD34'), isTrue);
      expect(looksLikeListerCode('LISTER-ABCD'), isTrue);
      expect(looksLikeListerCode('ABCD-1234'), isFalse);
      expect(looksLikeListerCode('LISTER-'), isFalse);
      expect(looksLikeListerCode(''), isFalse);
    });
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
