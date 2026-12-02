/**
 * データソースのファクトリ（プラットフォーム管理システム）
 *
 * 環境変数 VITE_DATA_SOURCE で切り替え可能:
 * - "localStorage" (デフォルト): ブラウザ内完結。デモ用
 * - "api": 本番ハイブリッド。API対応部分はRDS、未対応部分はlocalStorage
 */

import type { IDataSource } from './IDataSource';
import { LocalStorageDataSource } from './LocalStorageDataSource';
import { ApiDataSource } from './ApiDataSource';

const DATA_SOURCE_TYPE = import.meta.env.VITE_DATA_SOURCE || 'localStorage';

function createDataSource(): IDataSource {
  switch (DATA_SOURCE_TYPE) {
    case 'localStorage':
      return new LocalStorageDataSource();
    case 'api':
      return new ApiDataSource();
    default:
      return new LocalStorageDataSource();
  }
}

/** アプリ全体で使用するデータソースインスタンス（シングルトン） */
export const dataSource: IDataSource = createDataSource();
