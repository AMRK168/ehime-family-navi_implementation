import '../../../domain/models/poll.dart';

/// PollOption の JSON シリアライザ
class PollOptionSerializer {
  static PollOption fromJson(Map<String, dynamic> json) {
    return PollOption(
      optionId: json['option_id'] as String,
      eventId: json['event_id'] as String,
      label: json['label'] as String,
      voterIds: (json['voter_ids'] as List<dynamic>)
          .map((e) => e as String)
          .toList(),
    );
  }

  static Map<String, dynamic> toJson(PollOption option) {
    return {
      'option_id': option.optionId,
      'event_id': option.eventId,
      'label': option.label,
      'voter_ids': option.voterIds,
    };
  }
}

/// Poll の JSON シリアライザ
class PollSerializer {
  static Poll fromJson(Map<String, dynamic> json) {
    return Poll(
      pollId: json['poll_id'] as String,
      groupId: json['group_id'] as String,
      createdByUserId: json['created_by_user_id'] as String,
      question: json['question'] as String,
      options: (json['options'] as List<dynamic>)
          .map((e) => PollOptionSerializer.fromJson(e as Map<String, dynamic>))
          .toList(),
      deadline: DateTime.parse(json['deadline'] as String),
      isClosed: json['is_closed'] as bool,
    );
  }

  static Map<String, dynamic> toJson(Poll poll) {
    return {
      'poll_id': poll.pollId,
      'group_id': poll.groupId,
      'created_by_user_id': poll.createdByUserId,
      'question': poll.question,
      'options': poll.options.map(PollOptionSerializer.toJson).toList(),
      'deadline': poll.deadline.toUtc().toIso8601String(),
      'is_closed': poll.isClosed,
    };
  }
}
