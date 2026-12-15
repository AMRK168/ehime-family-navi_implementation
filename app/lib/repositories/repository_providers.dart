import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/api/api_client.dart';
import '../core/api/plain_dio.dart';
import 'attribute_repository.dart';
import 'business_repository.dart';
import 'event_repository.dart';
import 'log_repository.dart';
import 'reservation_repository.dart';
import 'submission_repository.dart';
import 'thread_repository.dart';
import 'visit_repository.dart';

/// 全 repository の Provider をここに集約する。画面はここから取得する。
/// 例外: AuthRepository は認証インターセプタを通さない Dio で使うため core/session/session_providers.dart が保持する。

final eventRepositoryProvider = Provider<EventRepository>(
  (ref) => EventRepository(ref.watch(apiDioProvider)),
);

final reservationRepositoryProvider = Provider<ReservationRepository>(
  (ref) => ReservationRepository(ref.watch(apiDioProvider)),
);

final visitRepositoryProvider = Provider<VisitRepository>(
  (ref) => VisitRepository(ref.watch(apiDioProvider)),
);

final submissionRepositoryProvider = Provider<SubmissionRepository>(
  (ref) => SubmissionRepository(
    ref.watch(apiDioProvider),
    ref.watch(plainDioProvider),
  ),
);

final businessRepositoryProvider = Provider<BusinessRepository>(
  (ref) => BusinessRepository(ref.watch(apiDioProvider)),
);

final threadRepositoryProvider = Provider<ThreadRepository>(
  (ref) => ThreadRepository(ref.watch(apiDioProvider)),
);

final attributeRepositoryProvider = Provider<AttributeRepository>(
  (ref) => AttributeRepository(ref.watch(apiDioProvider)),
);

final logRepositoryProvider = Provider<LogRepository>(
  (ref) => LogRepository(ref.watch(apiDioProvider)),
);
