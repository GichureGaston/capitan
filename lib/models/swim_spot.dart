import 'activity_rating.dart';

enum SpotKind { swim, dive }

extension SpotKindX on SpotKind {
  String get label => switch (this) {
    SpotKind.swim => 'Swim',
    SpotKind.dive => 'Dive',
  };
}

class SwimSpot {
  const SwimSpot({
    required this.osmId,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.distanceKm,
    required this.kind,
    this.surface,
    this.supervised,
    this.sport,
    this.conditions,
  });

  final String osmId;
  final String name;
  final double latitude;
  final double longitude;
  final double distanceKm;
  final SpotKind kind;
  final String? surface;
  final bool? supervised;
  final String? sport;

  final SpotConditions? conditions;

  bool get isDive => kind == SpotKind.dive;
  bool get isSwim => kind == SpotKind.swim;

  SwimSpot copyWith({SpotConditions? conditions}) => SwimSpot(
    osmId: osmId,
    name: name,
    latitude: latitude,
    longitude: longitude,
    distanceKm: distanceKm,
    kind: kind,
    surface: surface,
    supervised: supervised,
    sport: sport,
    conditions: conditions ?? this.conditions,
  );

  factory SwimSpot.fromOverpass(
    Map<String, dynamic> element, {
    required double distanceKm,
  }) {
    final type = element['type'] as String? ?? 'node';
    final id = element['id'] as int? ?? 0;
    double lat;
    double lon;
    if (element.containsKey('center')) {
      lat = (element['center']['lat'] as num).toDouble();
      lon = (element['center']['lon'] as num).toDouble();
    } else {
      lat = (element['lat'] as num).toDouble();
      lon = (element['lon'] as num).toDouble();
    }
    final tags = (element['tags'] as Map<String, dynamic>?) ?? const {};
    final kind = _kindForTags(tags);
    final name = (tags['name'] as String?)?.trim();
    return SwimSpot(
      osmId: '$type/$id',
      name: (name == null || name.isEmpty) ? _fallbackName(kind, tags) : name,
      latitude: lat,
      longitude: lon,
      distanceKm: distanceKm,
      kind: kind,
      surface: tags['surface'] as String?,
      supervised: tags['supervised'] == 'yes' ? true : null,
      sport: tags['sport'] as String?,
    );
  }

  static SpotKind _kindForTags(Map<String, dynamic> tags) {
    final sport = tags['sport'] as String?;
    if (sport == 'scuba_diving' || sport == 'diving') return SpotKind.dive;
    if (tags.containsKey('scuba_diving')) return SpotKind.dive;
    if (tags['leisure'] == 'dive_centre' || tags['amenity'] == 'dive_centre') {
      return SpotKind.dive;
    }
    return SpotKind.swim;
  }

  static String _fallbackName(SpotKind kind, Map<String, dynamic> tags) {
    if (kind == SpotKind.dive) {
      final siteType = tags['scuba_diving:type'] as String?;
      if (siteType != null && siteType.isNotEmpty) {
        return 'Dive site ($siteType)';
      }
      return 'Dive spot';
    }
    return 'Unnamed beach';
  }

  ActivityRating? get swimmingRating => conditions?.rating;

  String get kindLabel => kind.label;

  String get surfaceLabel {
    switch (surface) {
      case 'sand':
        return 'Sandy';
      case 'gravel':
        return 'Gravel';
      case 'pebblestone':
        return 'Pebbles';
      case 'shingle':
        return 'Shingle';
      case 'rock':
        return 'Rocky';
      case 'stones':
        return 'Stony';
      case null:
        return isDive ? 'Dive site' : 'Natural';
      default:
        return surface!;
    }
  }
}

class SpotConditions {
  const SpotConditions({
    required this.snapshot,
    required this.rating,
    required this.seaSurfaceTemp,
  });

  final ConditionsSnapshot snapshot;
  final ActivityRating rating;
  final double? seaSurfaceTemp;
}
