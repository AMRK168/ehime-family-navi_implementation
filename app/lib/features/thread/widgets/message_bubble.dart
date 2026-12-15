import 'package:flutter/material.dart';

import '../../../models/thread.dart';
import '../../common/format/date_format.dart';

/// スレッドの1件。運営は左、自分(申請者・事業者)は右、自動の知らせは中央に小さく出す。
class MessageBubble extends StatelessWidget {
  const MessageBubble({super.key, required this.message});

  final ThreadMessage message;

  static const String operatorLabel = '運営';
  static const String otherDeviceLabel = '同じ事業者の別の端末';
  static const String requestLabel = '変更の申請・相談';

  /// 自動の知らせ。システムの書き込みのほか、取り下げのような `kind=status` も知らせとして出す。
  bool get _isNotice =>
      message.from == ThreadMessageFrom.system ||
      message.kind == ThreadMessageKind.status;

  @override
  Widget build(BuildContext context) {
    if (_isNotice) return _Notice(message: message);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final own = message.from == ThreadMessageFrom.applicant;
    final label = own
        ? (message.mine ? null : otherDeviceLabel)
        : operatorLabel;
    final small = theme.textTheme.bodySmall;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      child: LayoutBuilder(
        builder: (context, constraints) => Align(
          alignment: own ? Alignment.centerRight : Alignment.centerLeft,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * 0.8),
            child: Column(
              crossAxisAlignment: own
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.start,
              children: [
                if (label != null) Text(label, style: small),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: own
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.kind == ThreadMessageKind.request)
                        Text(
                          requestLabel,
                          style: small?.copyWith(
                            color: scheme.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      Text(
                        message.body,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: own
                              ? scheme.onPrimaryContainer
                              : scheme.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
                Text(formatMonthDayTime(message.createdAt), style: small),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.message});

  final ThreadMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 8),
      child: Column(
        children: [
          Text(message.body, textAlign: TextAlign.center, style: style),
          Text(formatMonthDayTime(message.createdAt), style: style),
        ],
      ),
    );
  }
}
