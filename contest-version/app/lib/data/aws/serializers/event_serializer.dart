import '../../../domain/models/event.dart';

/// GeoLocation の JSON シリアライザ
class GeoLocationSerializer {
  static GeoLocation fromJson(Map<String, dynamic> json) {
    return GeoLocation(
      latitude: (json['latitude'] as num).toDouble(),
      longitude: (json['longitude'] as num).toDouble(),
      address: json['address'] as String?,
    );
  }

  static Map<String, dynamic> toJson(GeoLocation location) {
    return {
      'latitude': location.latitude,
      'longitude': location.longitude,
      'address': location.address,
    };
  }
}

/// Event の JSON シリアライザ
class EventSerializer {
  static Event fromJson(Map<String, dynamic> json) {
    return Event(
      id: (json['id'] ?? json['event_id']) as String,
      title: json['title'] as String,
      category: json['category'] as String,
      sponsorId: json['sponsor_id'] as String?,
      requiresReservation: json['requires_reservation'] as bool,
      dateTime: DateTime.parse(json['date_time'] as String),
      location: GeoLocation(
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
      ),
      createdAt: json['created_at'] != null
          ? DateTime.tryParse(json['created_at'] as String)
          : null,
    );
  }

  static Map<String, dynamic> toJson(Event event) {
    return {
      'id': event.id,
      'title': event.title,
      'category': event.category,
      'sponsor_id': event.sponsorId,
      'requires_reservation': event.requiresReservation,
      'date_time': event.dateTime.toUtc().toIso8601String(),
      'latitude': event.location.latitude,
      'longitude': event.location.longitude,
      'address': event.location.address,
    };
  }
}

/// EventDetail の JSON シリアライザ
class EventDetailSerializer {
  static EventDetail fromJson(Map<String, dynamic> json) {
    return EventDetail(
      id: (json['id'] ?? json['event_id']) as String,
      title: json['title'] as String,
      description: json['description'] as String,
      category: json['category'] as String,
      sponsorId: json['sponsor_id'] as String?,
      requiresReservation: json['requires_reservation'] as bool,
      dateTime: DateTime.parse(json['date_time'] as String),
      location: GeoLocation(
        latitude: (json['latitude'] as num).toDouble(),
        longitude: (json['longitude'] as num).toDouble(),
        address: json['address'] as String?,
      ),
      imageUrl: json['image_url'] as String?,
      reservationUrl: json['reservation_url'] as String?,
    );
  }

  static Map<String, dynamic> toJson(EventDetail event) {
    return {
      'id': event.id,
      'title': event.title,
      'description': event.description,
      'category': event.category,
      'sponsor_id': event.sponsorId,
      'requires_reservation': event.requiresReservation,
      'date_time': event.dateTime.toUtc().toIso8601String(),
      'latitude': event.location.latitude,
      'longitude': event.location.longitude,
      'address': event.location.address,
      'image_url': event.imageUrl,
      'reservation_url': event.reservationUrl,
    };
  }
}
