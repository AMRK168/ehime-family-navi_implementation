import '../../../domain/models/transport_ticket.dart';

/// TransportTicket の JSON シリアライザ
class TransportTicketSerializer {
  static TransportTicket fromJson(Map<String, dynamic> json) {
    return TransportTicket(
      ticketId: json['ticket_id'] as String,
      name: json['name'] as String,
      pointsCost: json['points_cost'] as int,
      validityType: json['validity_type'] as String,
      regionId: json['region_id'] as String,
    );
  }

  static Map<String, dynamic> toJson(TransportTicket ticket) {
    return {
      'ticket_id': ticket.ticketId,
      'name': ticket.name,
      'points_cost': ticket.pointsCost,
      'validity_type': ticket.validityType,
      'region_id': ticket.regionId,
    };
  }
}
