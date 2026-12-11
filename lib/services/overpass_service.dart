import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/swim_spot.dart';
import '../utils/geo.dart';
import 'open_meteo.dart';

class OverpassService {
  OverpassService({
    http.Client? client,
    this.endpoint = 'https://overpass-api.de/api/interpreter',
  }) : _client = client ?? http.Client();

  final http.Client _client;
  final String endpoint;

  Future<List<SwimSpot>> fetchSpots(
    double latitude,
    double longitude, {
    int radiusKm = 25,
    int limit = 30,
  }) async {
    final radiusM = (radiusKm * 1000).round();
    final query =
        '[out:json][timeout:30];('
        // Swimming spots
        'node["natural"="beach"](around:$radiusM,$latitude,$longitude);'
        'way["natural"="beach"](around:$radiusM,$latitude,$longitude);'
        'relation["natural"="beach"](around:$radiusM,$latitude,$longitude);'
        'node["leisure"="swimming_area"](around:$radiusM,$latitude,$longitude);'
        'way["leisure"="swimming_area"](around:$radiusM,$latitude,$longitude);'
        // Diving spots
        'node["sport"="scuba_diving"](around:$radiusM,$latitude,$longitude);'
        'way["sport"="scuba_diving"](around:$radiusM,$latitude,$longitude);'
        'relation["sport"="scuba_diving"](around:$radiusM,$latitude,$longitude);'
        'node["scuba_diving"](around:$radiusM,$latitude,$longitude);'
        'way["scuba_diving"](around:$radiusM,$latitude,$longitude);'
        'node["natural"="reef"](around:$radiusM,$latitude,$longitude);'
        'way["natural"="reef"](around:$radiusM,$latitude,$longitude);'
        ');out tags center 80;';

    final uri = Uri.parse(endpoint).replace(queryParameters: {'data': query});
    http.Response response;
    try {
      response = await _client
          .get(
            uri,
            headers: {
              'User-Agent': 'Capitan sea companion (Flutter app)',
              'Accept': 'application/json',
            },
          )
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw ApiException('The beach search timed out — try again.');
    } catch (e) {
      throw ApiException('Network error: $e');
    }
    if (response.statusCode != 200) {
      throw ApiException('Beach search failed (HTTP ${response.statusCode}).');
    }
    final decoded = jsonDecode(utf8.decode(response.bodyBytes));
    final elements = (decoded['elements'] as List?) ?? const [];

    final spots = <SwimSpot>[];
    final seenIds = <String>{};
    final seenNames = <String>{};
    for (final element in elements) {
      final map = element as Map<String, dynamic>;
      final tags = (map['tags'] as Map<String, dynamic>?) ?? const {};
      final type = map['type'] as String? ?? 'node';
      final id = map['id'];
      final osmId = '$type/$id';
      if (!seenIds.add(osmId)) continue;

      double spotLat;
      double spotLon;
      if (map.containsKey('center')) {
        final center = map['center'] as Map<String, dynamic>;
        spotLat = (center['lat'] as num).toDouble();
        spotLon = (center['lon'] as num).toDouble();
      } else if (map.containsKey('lat') && map.containsKey('lon')) {
        spotLat = (map['lat'] as num).toDouble();
        spotLon = (map['lon'] as num).toDouble();
      } else {
        continue;
      }

      final name = (tags['name'] as String?)?.trim().toLowerCase() ?? '';
      final sport = tags['sport'] as String?;
      final isDive = sport == 'scuba_diving' ||
          sport == 'diving' ||
          tags.containsKey('scuba_diving') ||
          tags['leisure'] == 'dive_centre' ||
          tags['amenity'] == 'dive_centre';
      final kindKey = isDive ? 'dive' : 'swim';
      final nameKey =
          '$kindKey|$name|${spotLat.toStringAsFixed(3)}|${spotLon.toStringAsFixed(3)}';
      if (name.isNotEmpty && !seenNames.add(nameKey)) continue;

      spots.add(
        SwimSpot.fromOverpass(
          map,
          distanceKm: distanceKm(latitude, longitude, spotLat, spotLon),
        ),
      );
    }

    spots.sort((a, b) => a.distanceKm.compareTo(b.distanceKm));
    return spots.take(limit).toList();
  }
}
