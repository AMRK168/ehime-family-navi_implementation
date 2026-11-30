import { Duration, TimeZone } from 'aws-cdk-lib';
import type * as lambda from 'aws-cdk-lib/aws-lambda';
import * as scheduler from 'aws-cdk-lib/aws-scheduler';
import { LambdaInvoke } from 'aws-cdk-lib/aws-scheduler-targets';
import { Construct } from 'constructs';

export interface CollectScheduleProps {
  collectFunction: lambda.IFunction;
}

/**
 * イベント収集の定期起動。毎日 JST 04:00(= UTC 19:00)に1回。
 * タイムゾーンを Asia/Tokyo で指定しているので UTC への換算はサービス側が行う。
 */
export class CollectSchedule extends Construct {
  public readonly schedule: scheduler.Schedule;

  constructor(scope: Construct, id: string, props: CollectScheduleProps) {
    super(scope, id);
    this.schedule = new scheduler.Schedule(this, 'Daily', {
      scheduleName: 'ehime-navi-v2-collect-daily',
      description: 'ehime-navi-v2 イベント収集(毎日 JST 04:00)',
      schedule: scheduler.ScheduleExpression.cron({
        minute: '0',
        hour: '4',
        timeZone: TimeZone.ASIA_TOKYO,
      }),
      timeWindow: scheduler.TimeWindow.off(),
      target: new LambdaInvoke(props.collectFunction, {
        // 起動に失敗しても再試行しない(翌日の実行に任せる)。二重実行で Gemini 呼び出しが増えないようにする。
        retryAttempts: 0,
        maxEventAge: Duration.hours(1),
      }),
    });
  }
}
