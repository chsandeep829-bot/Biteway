class BitewayAddressSuggestion {
  final String title;
  final String subtitle;
  final double latitude;
  final double longitude;

  const BitewayAddressSuggestion({
    required this.title,
    required this.subtitle,
    required this.latitude,
    required this.longitude,
  });

  factory BitewayAddressSuggestion.fromPhoton(Map<String, dynamic> feature) {
    final geometry = feature['geometry'] as Map?;
    final coordinates = geometry?['coordinates'] as List?;
    if (coordinates == null || coordinates.length < 2) {
      throw const FormatException('Photon result has no valid coordinates.');
    }

    final longitude = double.tryParse('${coordinates[0]}');
    final latitude = double.tryParse('${coordinates[1]}');
    if (latitude == null || longitude == null ||
        !latitude.isFinite || !longitude.isFinite ||
        latitude < -90 || latitude > 90 ||
        longitude < -180 || longitude > 180) {
      throw const FormatException('Photon result contains invalid coordinates.');
    }

    final properties = (feature['properties'] as Map?)?.cast<String, dynamic>() ?? {};
    final title = (properties['name'] ?? properties['street'] ??
        properties['district'] ?? properties['city'] ?? 'Selected place').toString();
    final subtitle = [
      properties['district'],
      properties['city'],
      properties['state'],
      properties['postcode'],
    ].where((value) => value != null && value.toString().isNotEmpty)
     .join(', ');

    return BitewayAddressSuggestion(
      title: title,
      subtitle: subtitle,
      latitude: latitude,
      longitude: longitude,
    );
  }
}
