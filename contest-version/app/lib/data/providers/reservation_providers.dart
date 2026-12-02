import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/reservation.dart';
import '../aws/aws_reservation_service.dart';
import 'aws_service_providers.dart';

/// 予約サービスプロバイダー
final reservationServiceProvider = Provider<AwsReservationService>((ref) {
  return AwsReservationService(ref.read(apiClientProvider));
});

/// 自分の予約一覧（active のみ）
final reservationsProvider =
    FutureProvider<List<ReservationWithEvent>>((ref) async {
  final service = ref.watch(reservationServiceProvider);
  return service.getReservations(status: 'active');
});

/// カレンダー表示用（月指定）
final calendarReservationsProvider = FutureProvider.family<
    Map<String, List<CalendarReservation>>, String>((ref, month) async {
  final service = ref.watch(reservationServiceProvider);
  return service.getCalendar(month: month);
});
