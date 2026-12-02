/// 曖昧検索サービス
/// ひらがな/カタカナ/ローマ字を統一して検索できるようにする。
/// 入力と対象テキストの両方をカタカナに正規化して部分一致検索を行う。
class FuzzySearchService {
  /// テキストが検索クエリにマッチするか判定する（曖昧検索）
  /// ひらがな→カタカナ変換、ローマ字→カタカナ変換を行い部分一致で判定
  static bool matches(String text, String query) {
    if (query.isEmpty) return true;
    if (text.isEmpty) return false;

    final normalizedText = _normalize(text.toLowerCase());
    final normalizedQuery = _normalize(query.toLowerCase());

    // 正規化後の部分一致
    if (normalizedText.contains(normalizedQuery)) return true;

    // 元テキスト同士の部分一致（漢字そのまま対応）
    if (text.toLowerCase().contains(query.toLowerCase())) return true;

    return false;
  }

  /// テキストを正規化する
  /// ひらがな→カタカナ変換 + ローマ字→カタカナ変換
  static String _normalize(String input) {
    var result = _hiraganaToKatakana(input);
    result = _romajiToKatakana(result);
    return result;
  }

  /// ひらがなをカタカナに変換する
  static String _hiraganaToKatakana(String input) {
    final buffer = StringBuffer();
    for (int i = 0; i < input.length; i++) {
      final code = input.codeUnitAt(i);
      // ひらがな範囲: U+3041 ~ U+3096
      if (code >= 0x3041 && code <= 0x3096) {
        buffer.writeCharCode(code + 0x60); // カタカナに変換
      } else {
        buffer.writeCharCode(code);
      }
    }
    return buffer.toString();
  }

  /// ローマ字をカタカナに変換する（基本的なヘボン式）
  static String _romajiToKatakana(String input) {
    // アルファベットが含まれない場合はスキップ
    if (!RegExp(r'[a-z]').hasMatch(input)) return input;

    var result = input;

    // 長い組み合わせから先に変換する
    const romajiMap = {
      // 拗音
      'sha': 'シャ', 'shi': 'シ', 'shu': 'シュ', 'sho': 'ショ',
      'cha': 'チャ', 'chi': 'チ', 'chu': 'チュ', 'cho': 'チョ',
      'tsu': 'ツ',
      'nya': 'ニャ', 'nyu': 'ニュ', 'nyo': 'ニョ',
      'hya': 'ヒャ', 'hyu': 'ヒュ', 'hyo': 'ヒョ',
      'mya': 'ミャ', 'myu': 'ミュ', 'myo': 'ミョ',
      'rya': 'リャ', 'ryu': 'リュ', 'ryo': 'リョ',
      'gya': 'ギャ', 'gyu': 'ギュ', 'gyo': 'ギョ',
      'bya': 'ビャ', 'byu': 'ビュ', 'byo': 'ビョ',
      'pya': 'ピャ', 'pyu': 'ピュ', 'pyo': 'ピョ',
      'jya': 'ジャ', 'jyu': 'ジュ', 'jyo': 'ジョ',
      // 基本音
      'ka': 'カ', 'ki': 'キ', 'ku': 'ク', 'ke': 'ケ', 'ko': 'コ',
      'sa': 'サ', 'si': 'シ', 'su': 'ス', 'se': 'セ', 'so': 'ソ',
      'ta': 'タ', 'ti': 'チ', 'tu': 'ツ', 'te': 'テ', 'to': 'ト',
      'na': 'ナ', 'ni': 'ニ', 'nu': 'ヌ', 'ne': 'ネ', 'no': 'ノ',
      'ha': 'ハ', 'hi': 'ヒ', 'hu': 'フ', 'fu': 'フ', 'he': 'ヘ', 'ho': 'ホ',
      'ma': 'マ', 'mi': 'ミ', 'mu': 'ム', 'me': 'メ', 'mo': 'モ',
      'ya': 'ヤ', 'yu': 'ユ', 'yo': 'ヨ',
      'ra': 'ラ', 'ri': 'リ', 'ru': 'ル', 're': 'レ', 'ro': 'ロ',
      'wa': 'ワ', 'wi': 'ヰ', 'we': 'ヱ', 'wo': 'ヲ',
      'nn': 'ン', 'n\'': 'ン',
      'ga': 'ガ', 'gi': 'ギ', 'gu': 'グ', 'ge': 'ゲ', 'go': 'ゴ',
      'za': 'ザ', 'zi': 'ジ', 'ji': 'ジ', 'zu': 'ズ', 'ze': 'ゼ', 'zo': 'ゾ',
      'da': 'ダ', 'di': 'ヂ', 'du': 'ヅ', 'de': 'デ', 'do': 'ド',
      'ba': 'バ', 'bi': 'ビ', 'bu': 'ブ', 'be': 'ベ', 'bo': 'ボ',
      'pa': 'パ', 'pi': 'ピ', 'pu': 'プ', 'pe': 'ペ', 'po': 'ポ',
      // 母音
      'a': 'ア', 'i': 'イ', 'u': 'ウ', 'e': 'エ', 'o': 'オ',
      // ン（単独n + 子音以外）
      'n': 'ン',
    };

    // 3文字→2文字→1文字の順で変換
    final buffer = StringBuffer();
    int i = 0;
    while (i < result.length) {
      bool matched = false;

      // 3文字チェック
      if (i + 3 <= result.length) {
        final three = result.substring(i, i + 3);
        if (romajiMap.containsKey(three)) {
          buffer.write(romajiMap[three]);
          i += 3;
          matched = true;
        }
      }

      // 2文字チェック
      if (!matched && i + 2 <= result.length) {
        final two = result.substring(i, i + 2);
        // 促音チェック（同じ子音の連続: kk, ss, tt等）
        if (two[0] == two[1] && RegExp(r'[bcdfghjklmpqrstvwxyz]').hasMatch(two[0])) {
          buffer.write('ッ');
          i += 1;
          matched = true;
        } else if (romajiMap.containsKey(two)) {
          buffer.write(romajiMap[two]);
          i += 2;
          matched = true;
        }
      }

      // 1文字チェック
      if (!matched) {
        final one = result.substring(i, i + 1);
        if (romajiMap.containsKey(one) && RegExp(r'[aeiou]').hasMatch(one)) {
          buffer.write(romajiMap[one]);
        } else {
          buffer.write(one);
        }
        i += 1;
      }
    }

    return buffer.toString();
  }
}
