import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/event.dart';
import '../organizer_contact.dart';

/// 「確認する」ボタン(主催者に電話して確かめる)。電話番号があるイベントだけ出す。
/// AI収集のイベントは、番号を出典のページから読み取ったことを下に書く。
class OrganizerCallButton extends ConsumerWidget {
  const OrganizerCallButton({
    super.key,
    required this.event,
    required this.via,
  });

  final Event event;
  final String via;

  static const String label = '確認する';

  static const String aiPhoneNote = '電話番号は出典のページから自動で読み取りました。出典のページでもご確認ください';

  /// このイベントに出すか(電話番号があるとき)。
  static bool isShownFor(Event event) =>
      event.contactPhone?.trim().isNotEmpty ?? false;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isShownFor(event)) return const SizedBox.shrink();
    final phone = event.contactPhone!.trim();
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () => OrganizerContact.call(
            context,
            ref,
            eventId: event.eventId,
            phone: phone,
            via: via,
          ),
          icon: const Icon(Icons.phone),
          label: const Text(label),
        ),
        if (event.isAiCollected)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              aiPhoneNote,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}
