/** 座標の出どころ。google の座標だけ、規約で30日までしか保存できない(core/geo.ts)。 */
export type CoordsSource = 'google' | 'gsi' | 'manual';

export interface LatLng {
  lat: number;
  lng: number;
  source?: CoordsSource;
  /** Google の place_id。規約上、期限なく保存してよい。 */
  placeId?: string;
}

/** 検索のヒント。収集元や場所から分かる市町名(例: 「新居浜市」)。同名の施設を取り違えにくくする。 */
export interface GeocodeHint {
  municipality?: string;
}

/** 場所の名前から座標を引く。見つからない・粗すぎる・失敗・通信エラーは null を返す(例外にしない)ことが期待値。 */
export type Geocoder = (locationName: string, hint?: GeocodeHint) => Promise<LatLng | null>;