import 'dart:convert';

import 'package:biteway_shared_models/biteway_shared_models.dart';
import 'package:http/http.dart' as http;

class PhotonAddressSearch {
  final http.Client _client;

  PhotonAddressSearch({http.Client? client}) : _client = client ?? http.Client();

  Future<List<BitewayAddressSuggestion>> search(
    String query, {
    double? aroundLatitude,
    double? aroundLongitude,
    int limit = 6,
  }) async {
    final normalized = query.trim();
    if (normalized.length < 3) return const [];
    final params = <String, String>{
      'q': normalized,
      'limit': limit.clamp(1, 10).toString(),
      'lang': 'en',
    };
    if (aroundLatitude != null && aroundLongitude != null) {
      params['lat'] = aroundLatitude.toString();
      params['lon'] = aroundLongitude.toString();
    }

    final uri = Uri.https('photon.komoot.io', '/api/', params);
    final response = await _client.get(
      uri,
      headers: const {'User-Agent': 'BitewayAndroid/1.0'},
    ).timeout(const Duration(seconds: 12));
    if (response.statusCode != 200) {
      throw Exception('Address search is temporarily unavailable.');
    }

    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Invalid address search response.');
    }
    final features = decoded['features'];
    if (features is! List) return const [];

    return features
        .whereType<Map>()
        .map((feature) => BitewayAddressSuggestion.fromPhoton(
              Map<String, dynamic>.from(feature),
            ))
        .toList(growable: false);
  }

  void close() => _client.close();
}
