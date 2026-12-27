import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:maplibre_gl/maplibre_gl.dart';

class BitewayLocation {
  final double latitude;
  final double longitude;
  final String addressLine;
  final String locality;
  final String city;
  final String state;
  final String postalCode;

  const BitewayLocation({
    required this.latitude,
    required this.longitude,
    required this.addressLine,
    required this.locality,
    required this.city,
    required this.state,
    required this.postalCode,
  });

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    'addressLine': addressLine,
    'locality': locality,
    'city': city,
    'state': state,
    'postalCode': postalCode,
  };
}

/// GPS-first location confirmation used by Biteway customer and restaurant apps.
/// Location is never saved or shared until the user taps Confirm.
class BitewayLocationPicker extends StatefulWidget {
  const BitewayLocationPicker({super.key});

  static Future<BitewayLocation?> show(BuildContext context) =>
      showDialog<BitewayLocation>(
        context: context,
        barrierDismissible: false,
        builder: (_) => const BitewayLocationPicker(),
      );

  @override
  State<BitewayLocationPicker> createState() => _BitewayLocationPickerState();
}

class _BitewayLocationPickerState extends State<BitewayLocationPicker> {
  static const _fallback = LatLng(16.5062, 80.6480);
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';
  MapLibreMapController? _map;
  LatLng _point = _fallback;
  final _address = TextEditingController();
  final _locality = TextEditingController();
  final _city = TextEditingController();
  final _state = TextEditingController(text: 'Andhra Pradesh');
  final _postal = TextEditingController();
  bool _locating = true;
  bool _resolving = false;
  String _message = 'Finding your current location…';

  @override
  void initState() {
    super.initState();
    _locate();
  }

  @override
  void dispose() {
    _address.dispose();
    _locality.dispose();
    _city.dispose();
    _state.dispose();
    _postal.dispose();
    super.dispose();
  }

  Future<void> _locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw Exception('Turn on device location to detect your address.');
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        throw Exception('Location permission is needed. You can still tap the map to choose a place.');
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      if (!mounted) return;
      setState(() {
        _point = LatLng(p.latitude, p.longitude);
        _locating = false;
        _message = 'Confirm the pin is at your exact entrance.';
      });
      _map?.animateCamera(CameraUpdate.newLatLngZoom(_point, 17));
      await _reverseGeocode();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locating = false;
        _message = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _select(LatLng point) async {
    _map?.animateCamera(CameraUpdate.newLatLngZoom(point, 17));
    setState(() {
      _point = point;
      _message = 'Getting address…';
    });
    await _reverseGeocode();
  }

  Future<void> _reverseGeocode() async {
    setState(() => _resolving = true);
    try {
      final uri = Uri.https('photon.komoot.io', '/reverse', {
        'lat': _point.latitude.toString(),
        'lon': _point.longitude.toString(),
        'lang': 'en',
      });
      final response = await http.get(uri, headers: {'User-Agent': 'BitewayAndroid/1.0'}).timeout(const Duration(seconds: 12));
      if (response.statusCode != 200) throw Exception('Address lookup unavailable');
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final features = data['features'] as List? ?? [];
      if (features.isEmpty) throw Exception('No address found here. Enter the address manually.');
      final p = (features.first as Map)['properties'] as Map;
      final street = (p['street'] ?? p['name'] ?? '').toString();
      final house = (p['housenumber'] ?? '').toString();
      _address.text = [house, street].where((x) => x.trim().isNotEmpty).join(' ').isEmpty
          ? (p['name'] ?? p['district'] ?? '').toString()
          : [house, street].where((x) => x.trim().isNotEmpty).join(' ');
      _locality.text = (p['suburb'] ?? p['district'] ?? p['locality'] ?? '').toString();
      _city.text = (p['city'] ?? p['county'] ?? p['state'] ?? '').toString();
      _state.text = (p['state'] ?? 'Andhra Pradesh').toString();
      _postal.text = (p['postcode'] ?? '').toString();
      if (mounted) setState(() => _message = 'Review the address and adjust the pin if needed.');
    } catch (e) {
      if (mounted) setState(() => _message = e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _resolving = false);
    }
  }

  void _confirm() {
    if (_address.text.trim().isEmpty || _city.text.trim().isEmpty ||
        _state.text.trim().isEmpty || !RegExp(r'^\d{6}$').hasMatch(_postal.text.trim())) {
      setState(() => _message = 'Enter street/area, city, state and a valid 6-digit PIN code.');
      return;
    }
    Navigator.of(context).pop(BitewayLocation(
      latitude: _point.latitude,
      longitude: _point.longitude,
      addressLine: _address.text.trim(),
      locality: _locality.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      postalCode: _postal.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm your location'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 260,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: MapLibreMap(
                      initialCameraPosition: CameraPosition(target: _point, zoom: 15),
                      styleString: _style,
                      trackCameraPosition: true,
                      onMapCreated: (controller) {
                        _map = controller;
                        if (!_locating) controller.animateCamera(CameraUpdate.newLatLngZoom(_point, 17));
                      },
                      onMapClick: (_, point) => _select(point),
                    ),
                  ),
                  const IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 30),
                        child: Icon(Icons.location_pin, size: 48, color: Color(0xFFFF5B45)),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10, bottom: 10,
                    child: FloatingActionButton.small(
                      heroTag: 'biteway_current_location',
                      onPressed: _locate,
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(_message, style: Theme.of(context).textTheme.bodySmall),
            if (_locating || _resolving) const LinearProgressIndicator(),
            const SizedBox(height: 10),
            TextField(controller: _address, decoration: const InputDecoration(labelText: 'House / street / building')),
            TextField(controller: _locality, decoration: const InputDecoration(labelText: 'Area / landmark')),
            TextField(controller: _city, decoration: const InputDecoration(labelText: 'City')),
            TextField(controller: _state, decoration: const InputDecoration(labelText: 'State')),
            TextField(controller: _postal, keyboardType: TextInputType.number, maxLength: 6,
              decoration: const InputDecoration(labelText: '6-digit PIN code', counterText: '')),
            const SizedBox(height: 4),
            Text('Map data © OpenStreetMap contributors · OpenFreeMap',
              style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: _confirm, child: const Text('Confirm location')),
    ],
  );
}


class BitewayMapPoint {
  final double latitude;
  final double longitude;
  final String color;
  final String label;
  const BitewayMapPoint({required this.latitude, required this.longitude, this.color = '#FF5B45', this.label = ''});
}

/// Read-only operations map for restaurants, delivery partners and active orders.
class BitewayTrackingMap extends StatefulWidget {
  final List<BitewayMapPoint> points;
  final double height;
  const BitewayTrackingMap({super.key, required this.points, this.height = 280});

  @override
  State<BitewayTrackingMap> createState() => _BitewayTrackingMapState();
}

class _BitewayTrackingMapState extends State<BitewayTrackingMap> {
  MapLibreMapController? _controller;
  static const _fallback = LatLng(16.5062, 80.6480);

  LatLng get _center {
    if (widget.points.isEmpty) return _fallback;
    final lat = widget.points.fold<double>(0, (sum, p) => sum + p.latitude) / widget.points.length;
    final lon = widget.points.fold<double>(0, (sum, p) => sum + p.longitude) / widget.points.length;
    return LatLng(lat, lon);
  }

  double get _zoom {
    if (widget.points.length < 2) return 15;
    final latitudes = widget.points.map((p) => p.latitude);
    final longitudes = widget.points.map((p) => p.longitude);
    final spread = [
      latitudes.reduce((a, b) => a > b ? a : b) - latitudes.reduce((a, b) => a < b ? a : b),
      longitudes.reduce((a, b) => a > b ? a : b) - longitudes.reduce((a, b) => a < b ? a : b),
    ].reduce((a, b) => a > b ? a : b);
    if (spread > 5) return 5;
    if (spread > 2) return 7;
    if (spread > 0.5) return 9;
    if (spread > 0.1) return 11;
    return 13;
  }

  Future<void> _drawPoints() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.clearCircles();
      if (widget.points.isEmpty) return;
      await controller.addCircles(widget.points.map((p) => CircleOptions(
        geometry: LatLng(p.latitude, p.longitude),
        circleRadius: 9,
        circleColor: p.color,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      )).toList());
      await controller.animateCamera(CameraUpdate.newLatLngZoom(_center, _zoom));
    } catch (_) {
      // The map may still be loading; onStyleLoadedCallback retries.
    }
  }

  @override
  void didUpdateWidget(covariant BitewayTrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _drawPoints();
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: MapLibreMap(
        initialCameraPosition: CameraPosition(target: _center, zoom: _zoom),
        styleString: 'https://tiles.openfreemap.org/styles/liberty',
        onMapCreated: (controller) => _controller = controller,
        onStyleLoadedCallback: _drawPoints,
      ),
    ),
  );
}
).hasMatch(_postal.text.trim())) {
      setState(() => _message = 'Enter street/area, city, state and a valid 6-digit PIN code.');
      return;
    }
    Navigator.of(context).pop(BitewayLocation(
      latitude: _point.latitude,
      longitude: _point.longitude,
      addressLine: _address.text.trim(),
      locality: _locality.text.trim(),
      city: _city.text.trim(),
      state: _state.text.trim(),
      postalCode: _postal.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Confirm your location'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              height: 260,
              child: Stack(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: MapLibreMap(
                      initialCameraPosition: CameraPosition(target: _point, zoom: 15),
                      styleString: _style,
                      trackCameraPosition: true,
                      onMapCreated: (controller) {
                        _map = controller;
                        if (!_locating) controller.animateCamera(CameraUpdate.newLatLngZoom(_point, 17));
                      },
                      onMapClick: (_, point) => _select(point),
                    ),
                  ),
                  const IgnorePointer(
                    child: Center(
                      child: Padding(
                        padding: EdgeInsets.only(bottom: 30),
                        child: Icon(Icons.location_pin, size: 48, color: Color(0xFFFF5B45)),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 10, bottom: 10,
                    child: FloatingActionButton.small(
                      heroTag: 'biteway_current_location',
                      onPressed: _locate,
                      child: const Icon(Icons.my_location),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Text(_message, style: Theme.of(context).textTheme.bodySmall),
            if (_locating || _resolving) const LinearProgressIndicator(),
            const SizedBox(height: 10),
            TextField(controller: _address, decoration: const InputDecoration(labelText: 'House / street / building')),
            TextField(controller: _locality, decoration: const InputDecoration(labelText: 'Area / landmark')),
            TextField(controller: _city, decoration: const InputDecoration(labelText: 'City')),
            TextField(controller: _state, decoration: const InputDecoration(labelText: 'State')),
            TextField(controller: _postal, keyboardType: TextInputType.number, maxLength: 6,
              decoration: const InputDecoration(labelText: '6-digit PIN code', counterText: '')),
            const SizedBox(height: 4),
            Text('Map data © OpenStreetMap contributors · OpenFreeMap',
              style: Theme.of(context).textTheme.labelSmall),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
      FilledButton(onPressed: _confirm, child: const Text('Confirm location')),
    ],
  );
}


class BitewayMapPoint {
  final double latitude;
  final double longitude;
  final String color;
  final String label;
  const BitewayMapPoint({required this.latitude, required this.longitude, this.color = '#FF5B45', this.label = ''});
}

/// Read-only operations map for restaurants, delivery partners and active orders.
class BitewayTrackingMap extends StatefulWidget {
  final List<BitewayMapPoint> points;
  final double height;
  const BitewayTrackingMap({super.key, required this.points, this.height = 280});

  @override
  State<BitewayTrackingMap> createState() => _BitewayTrackingMapState();
}

class _BitewayTrackingMapState extends State<BitewayTrackingMap> {
  MapLibreMapController? _controller;
  static const _fallback = LatLng(16.5062, 80.6480);

  LatLng get _center {
    if (widget.points.isEmpty) return _fallback;
    final lat = widget.points.fold<double>(0, (sum, p) => sum + p.latitude) / widget.points.length;
    final lon = widget.points.fold<double>(0, (sum, p) => sum + p.longitude) / widget.points.length;
    return LatLng(lat, lon);
  }

  double get _zoom {
    if (widget.points.length < 2) return 15;
    final latitudes = widget.points.map((p) => p.latitude);
    final longitudes = widget.points.map((p) => p.longitude);
    final spread = [
      latitudes.reduce((a, b) => a > b ? a : b) - latitudes.reduce((a, b) => a < b ? a : b),
      longitudes.reduce((a, b) => a > b ? a : b) - longitudes.reduce((a, b) => a < b ? a : b),
    ].reduce((a, b) => a > b ? a : b);
    if (spread > 5) return 5;
    if (spread > 2) return 7;
    if (spread > 0.5) return 9;
    if (spread > 0.1) return 11;
    return 13;
  }

  Future<void> _drawPoints() async {
    final controller = _controller;
    if (controller == null) return;
    try {
      await controller.clearCircles();
      if (widget.points.isEmpty) return;
      await controller.addCircles(widget.points.map((p) => CircleOptions(
        geometry: LatLng(p.latitude, p.longitude),
        circleRadius: 9,
        circleColor: p.color,
        circleStrokeColor: '#FFFFFF',
        circleStrokeWidth: 2,
      )).toList());
      await controller.animateCamera(CameraUpdate.newLatLngZoom(_center, _zoom));
    } catch (_) {
      // The map may still be loading; onStyleLoadedCallback retries.
    }
  }

  @override
  void didUpdateWidget(covariant BitewayTrackingMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _drawPoints();
    });
  }

  @override
  Widget build(BuildContext context) => SizedBox(
    height: widget.height,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: MapLibreMap(
        initialCameraPosition: CameraPosition(target: _center, zoom: _zoom),
        styleString: 'https://tiles.openfreemap.org/styles/liberty',
        onMapCreated: (controller) => _controller = controller,
        onStyleLoadedCallback: _drawPoints,
      ),
    ),
  );
}
