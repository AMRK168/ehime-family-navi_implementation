import * as budgets from 'aws-cdk-lib/aws-budgets';
import * as ses from 'aws-cdk-lib/aws-ses';
import { Construct } from 'constructs';

export interface MailIdentitiesProps {
  senderEmail: string;
  operatorEmail: string;
}

/**
 * SES のメールアドレスID。作成すると AWS から確認メールが届くので、受信者が手動でリンクを開いて承認する。
 * SES はサンドボックス中、宛先も検証済みIDである必要があるため、運営アドレスも別ならIDを作る。
 */
export class MailIdentities extends Construct {
  constructor(scope: Construct, id: string, props: MailIdentitiesProps) {
    super(scope, id);
    new ses.EmailIdentity(this, 'Sender', { identity: ses.Identity.email(props.senderEmail) });
    if (props.operatorEmail !== props.senderEmail) {
      new ses.EmailIdentity(this, 'Operator', { identity: ses.Identity.email(props.operatorEmail) });
    }
  }
}

export interface BillingAlertProps {
  operatorEmail: string;
  /** 月額の上限(USD)。 */
  limitUsd: number;
}

/**
 * 請求アラート。月額が上限を超えた(実績)か、超える見込み(予測)のときに運営へメールする。
 * 前回(Bedrock + NAT)のように気づかないまま消費するのを防ぐための低閾値。
 * 予測通知は AWS 側で利用開始から約5週間分のデータが無いと発火しない。
 */
export class BillingAlert extends Construct {
  constructor(scope: Construct, id: string, props: BillingAlertProps) {
    super(scope, id);
    const subscriber = { subscriptionType: 'EMAIL', address: props.operatorEmail };
    const notification = (type: 'ACTUAL' | 'FORECASTED') => ({
      notificationType: type,
      comparisonOperator: 'GREATER_THAN',
      threshold: 100,
      thresholdType: 'PERCENTAGE',
    });

    new budgets.CfnBudget(this, 'MonthlyCost', {
      budget: {
        budgetName: 'ehime-navi-v2-monthly-cost',
        budgetType: 'COST',
        timeUnit: 'MONTHLY',
        budgetLimit: { amount: props.limitUsd, unit: 'USD' },
      },
      notificationsWithSubscribers: [
        { notification: notification('ACTUAL'), subscribers: [subscriber] },
        { notification: notification('FORECASTED'), subscribers: [subscriber] },
      ],
    });
  }
}
