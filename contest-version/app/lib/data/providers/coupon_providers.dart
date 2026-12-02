import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/spot_coupon.dart';

/// アクティブなクーポンのプロバイダー
///
/// event_id をキーにした SpotCoupon のマップ。
/// 現時点ではバックエンド未対応のため空マップで初期化。
/// 将来 spot_coupons テーブルを追加し、イベント取得時に
/// LEFT JOIN でクーポン情報を含めた際にここへ流し込む。
///
/// UIはこのプロバイダーを参照し、クーポンが存在する場合のみ
/// イベントカード右上に 🎟 バッジ(20px)を表示する。
/// クーポンが存在しない場合、UIに一切の変化を与えない。
final activeCouponsProvider = StateProvider<Map<String, SpotCoupon>>((ref) => {});
