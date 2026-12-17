// 「中止」「延期」の判定(2026-12-16)。出典で中止・延期が告知された催しは、アプリから隠す。
// 「雨天中止」「中止の場合は」のような条件つきの言い方は、中止の告知として扱わない。

const CANCEL_RE = /(中止|延期|見合わせ|取りやめ|取り止め|取止め)/;
/** 条件つきの中止・延期(「雨天中止」「荒天の場合は延期」「中止の場合はお知らせします」「小雨決行」)。 */
const CONDITIONAL_RE =
  /(雨天|荒天|悪天候|天候不良|天候|雨|台風|警報|アラート|火災|災害|感染)[^、。/\n]{0,10}?(中止|延期)|(中止|延期)(の場合|する場合|となる場合|になる場合|の際|時は|のときは|の可能性|の判断|決定時|等の)/g;
/** 名前に付いた中止・延期の印(「【中止】」「の開催を中止します」など)。照合のときに外す。 */
const CANCEL_PHRASE =
  /[【\[(〔]\s*(開催)?(中止|延期)\s*[】\])〕]|(の)?(開催)?(を)?(中止|延期)(します|しました|となりました|になりました|決定|のお知らせ|のご案内|について)?/g;

/** 文に中止・延期の告知があるか(条件つきの言い方は除く)。 */
export function saysCancelled(text: string): boolean {
  return CANCEL_RE.test(text.normalize('NFKC').replace(CONDITIONAL_RE, ''));
}

/** 中止・延期の印を外した名前(既存のイベントと照合するため)。外して空になるなら元のまま。 */
export function withoutCancelWords(title: string): string {
  const t = title.normalize('NFKC').replace(CANCEL_PHRASE, '').trim();
  return t || title;
}
