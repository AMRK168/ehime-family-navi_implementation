import 'package:flutter/material.dart';

/// プライバシーポリシー(アプリ内ページ)。本文はドラフト。公開前に法務確認が必要。
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  static const List<({String heading, String body})> _sections = [
    (
      heading: '1. このポリシーについて',
      body:
          'えひめファミリーナビ(以下「本アプリ」)は実証実験として提供しています。'
          '本アプリで取り扱う情報と、その目的をご説明します。',
    ),
    (
      heading: '2. 取得する情報と目的',
      body:
          '・匿名ゲストID: ログイン不要で使えるよう、端末ごとに自動で発行します。氏名やメールアドレスとは結びつきません。目的は機能の提供です。\n'
          '・任意の匿名属性: 家族の人数、年代、お住まいの市町、興味のあるカテゴリです。入力は任意で、番地・氏名などは取得しません。目的は利用層の把握と、あなた向けのおすすめの順位づけです。\n'
          '・参加の記録: 「行ってきた」の記録と、スケジュールに入れた予定です。あなた向けのおすすめの順位づけ(過去に参加したジャンルに近いイベントを上に出す)に使います。他の利用者には表示されず、運営も個人を特定できる形では扱いません。\n'
          '・利用ログ: 画面の表示、検索、予定に入れる操作、閲覧したイベントなどの操作記録です。目的はアプリの改善と実証実験の評価です。\n'
          '・掲載申請時の連絡先: イベント掲載を申請した場合のみ、連絡先の電話番号をお預かりします。目的は運営が実在確認の連絡をすることです。'
          '「掲載してよい」を選んだ場合に限り、承認後に掲載情報として公開します。',
    ),
    (
      heading: '3. 連絡先の取り扱い',
      body: '掲載申請の連絡先は、匿名属性・利用ログとは結合も突き合わせもしません。',
    ),
    (
      heading: '4. 端末内だけに保存する情報',
      body:
          'ニックネーム、テーマ設定は端末内に保存します。ニックネームはサーバーに送りません。'
          '設定画面の「データをリセット」で、端末内のデータをすべて削除できます。',
    ),
    (
      heading: '5. 外部への送信先',
      body:
          '・Amazon Web Services(AWS): 申請内容、匿名属性、利用ログの保存と画像の配信に使います。'
          '開発中の保存先はオーストラリア(シドニー)のデータセンターです。\n'
          '・LINE: 「LINEで共有」ボタンを押したときだけ、共有するリンクとイベント名をLINEの共有画面に渡します。\n'
          '・Google Gemini: 運営がWeb上の公開イベント情報を集める処理(収集側)でのみ使います。'
          '本アプリの利用者の情報は送りません。\n'
          '・Google(Geocoding API): イベントの開催場所の名前から地図上の位置を調べるために、運営側の処理でのみ使います。'
          '送るのは開催場所の名前だけで、本アプリの利用者の情報は送りません。\n'
          '・Google(Maps): 地図で探す画面を開いたとき、地図の表示のために、お使いのブラウザがGoogleのサーバーに接続します。',
    ),
    (
      heading: '6. 保管期間・第三者提供・削除の依頼',
      body: '【要確認】保管期間、法令に基づく場合の第三者提供、削除の依頼方法は、公開前に確定して記載します。',
    ),
    (
      heading: '7. お問い合わせ先',
      body: '運営: 【運営の名称・連絡先を記載】',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text('プライバシーポリシー')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.secondaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'ドラフト。公開前に法務確認が必要',
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.onSecondaryContainer,
              ),
            ),
          ),
          for (final s in _sections) ...[
            const SizedBox(height: 20),
            Text(s.heading, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Text(s.body, style: theme.textTheme.bodyMedium),
          ],
        ],
      ),
    );
  }
}
