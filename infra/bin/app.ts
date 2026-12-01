#!/usr/bin/env node
import { App } from 'aws-cdk-lib';
import { loadDeployConfig, resolveRegion } from '../lib/config';
import { EhimeNaviStack } from '../lib/ehime-navi-stack';
const app = new App();
// 必須値が無い場合はここで例外になり、synth / deploy が止まる。
const config = loadDeployConfig(app);
new EhimeNaviStack(app, 'EhimeNaviV2', {
  config,
  // アカウントは --profile から CDK が解決する。未解決(認証情報なしの synth)でも動くようにしておく。
  env: { account: process.env.CDK_DEFAULT_ACCOUNT, region: resolveRegion(app) },
  description: 'えひめファミリーナビ v2 (実証実験・サーバーレス構成)',
});
