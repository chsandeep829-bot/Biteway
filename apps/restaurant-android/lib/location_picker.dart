import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:maplibre/maplibre.dart';

class BitewayPickedLocation {
  const BitewayPickedLocation({
    required this.latitude,
    required this.longitude,
    required this.addressLine,
    required this.locality,
    required this.city,
    required this.state,
    required this.postalCode,
  });
  final double latitude;
  final double longitude;
  final String addressLine;
  final String locality;
  final String city;
  final String state;
  final String postalCode;
}

class BitewayLocationPicker extends StatefulWidget {
  const BitewayLocationPicker({
    super.key,
    this.accent = const Color(0xFFFF5B45),
    this.title = 'Confirm your location',
  });
  final Color accent;
  final String title;

  @override
  State<BitewayLocationPicker> createState() => _BitewayLocationPickerState();
}

class _BitewayLocationPickerState extends State<BitewayLocationPicker> {
  static const _style = 'https://tiles.openfreemap.org/styles/liberty';
  MapController? _controller;
  final _search = TextEditingController();
  double _lat = 20.5937;
  double _lon = 78.9629;
  String _address = 'Move the map to place the pin at your doorstep.';
  String _locality = '', _city = '', _state = '', _postalCode = '';
  bool _busy = false, _locating = true;
  int _lookupVersion = 0;

  @override
  void initState() {
    super.initState();
    _locateCurrentPosition();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _locateCurrentPosition() async {
    try {
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied ||
          permission == LocationPermission.deniedForever) {
        if (mounted) setState(() => _address = 'Allow location access or search for your address.');
        return;
      }
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (mounted) setState(() => _address = 'Turn on device location, or search for your address.');
        return;
      }
      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(accuracy: LocationAccuracy.high),
      );
      _lat = position.latitude;
      _lon = position.longitude;
      await _controller?.animateCamera(
        CameraUpdate.position(center: Geographic(lon: _lon, lat: _lat), zoom: 16),
      );
      await _reverseGeocode();
    } catch (_) {
      if (mounted) setState(() => _address = 'Could not detect GPS. Search or move the map pin.');
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _reverseGeocode() async {
    final version = ++_lookupVersion;
    try {
      final places = await placemarkFromCoordinates(_lat, _lon);
      if (places.isEmpty || !mounted || version != _lookupVersion) return;
      final p = places.first;
      final line = [p.name, p.street].where((x) => x != null && x.trim().isNotEmpty).toSet().join(', ');
      final locality = (p.subLocality ?? '').trim();
      final city = (p.locality ?? p.subAdministrativeArea ?? '').trim();
      final state = (p.administrativeArea ?? '').trim();
      final pin = (p.postalCode ?? '').trim();
      setState(() {
        _address = [line, locality, city, state, pin].where((x) => x.isNotEmpty).join(', ');
        _locality = locality;
        _city = city;
        _state = state;
        _postalCode = pin;
      });
    } catch (_) {
      if (mounted && version == _lookupVersion) {
        setState(() => _address = 'Pin: ${_lat.toStringAsFixed(6)}, ${_lon.toStringAsFixed(6)}');
      }
    }
  }

  Future<void> _searchAddress() async {
    final query = _search.text.trim();
    if (query.isEmpty) return;
    setState(() => _busy = true);
    try {
      final results = await locationFromAddress(query);
      if (results.isEmpty) throw Exception('No matching address found.');
      _lat = results.first.latitude;
      _lon = results.first.longitude;
      await _controller?.animateCamera(
        CameraUpdate.position(center: Geographic(lon: _lon, lat: _lat), zoom: 16),
      );
      await _reverseGeocode();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not find that address. Try adding city and PIN code.')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _confirm() {
    Navigator.of(context).pop(BitewayPickedLocation(
      latitude: _lat,
      longitude: _lon,
      addressLine: _address.split(',').take(2).join(',').trim(),
      locality: _locality,
      city: _city,
      state: _state,
      postalCode: _postalCode,
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title, style: const TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          IconButton(
            tooltip: 'Use my current location',
            onPressed: _locating ? null : _locateCurrentPosition,
            icon: const Icon(Icons.my_location),
          ),
        ],
      ),
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
          child: Row(children: [
            Expanded(child: TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              onSubmitted: (_) => _searchAddress(),
              decoration: const InputDecoration(
                hintText: 'Search area, street or landmark',
                prefixIcon: Icon(Icons.search),
                border: OutlineInputBorder(),
              ),
            )),
            const SizedBox(width: 8),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: widget.accent),
              onPressed: _busy ? null : _searchAddress,
              icon: const Icon(Icons.arrow_forward),
            ),
          ]),
        ),
        Expanded(
          child: Stack(alignment: Alignment.center, children: [
            MapLibreMap(
              options: MapOptions(
                style: MapStyle.url(_style),
                initCamera: CameraUpdate.position(
                  center: Geographic(lon: _lon, lat: _lat), zoom: 5,
                ),
                maxZoom: 19,
                minZoom: 3,
                movements: MapMovements(pitch: false, rotate: false),
              ),
              onMapCreated: (controller) {
                _controller = controller;
                if (!_locating) {
                  controller.animateCamera(CameraUpdate.position(
                    center: Geographic(lon: _lon, lat: _lat), zoom: 16,
                  ));
                }
              },
              onCameraMoveEnd: (event) {
                _lat = event.camera.center.lat;
                _lon = event.camera.center.lon;
                _reverseGeocode();
              },
            ),
            IgnorePointer(child: Padding(
              padding: const EdgeInsets.only(bottom: 34),
              child: Icon(Icons.location_pin, size: 48, color: widget.accent),
            )),
            Positioned(
              left: 10, bottom: 8,
              child: DecoratedBox(
                decoration: BoxDecoration(color: Colors.white.withOpacity(.92), borderRadius: BorderRadius.circular(5)),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                  child: Text('© OpenStreetMap contributors · OpenFreeMap', style: TextStyle(color: Colors.black87, fontSize: 10)),
                ),
              ),
            ),
            if (_busy || _locating)
              const Positioned(top: 12, child: Card(child: Padding(
                padding: EdgeInsets.all(9), child: Row(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 8), Text('Finding location…'),
                ]),
              ))),
          ]),
        ),
        SafeArea(top: false, child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('DELIVER TO THIS LOCATION', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1)),
            const SizedBox(height: 5),
            Text(_address, maxLines: 3, overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: widget.accent, minimumSize: const Size.fromHeight(50)),
              onPressed: _busy ? null : _confirm,
              child: const Text('Confirm this location'),
            ),
          ]),
        )),
      ]),
    );
  }
}

class BitewayMapPoint {
  const BitewayMapPoint({required this.latitude, required this.longitude, this.label = ''});
  final double latitude;
  final double longitude;
  final String label;
}

class BitewayMapOverview extends StatelessWidget {
  const BitewayMapOverview({super.key, required this.points, this.height = 260});
  final List<BitewayMapPoint> points;
  final double height;

  @override
  Widget build(BuildContext context) {
    final valid = points.where((p) => p.latitude.abs() <= 90 && p.longitude.abs() <= 180).toList();
    final center = valid.isEmpty
        ? const Geographic(lon: 78.9629, lat: 20.5937)
        : Geographic(lon: valid.first.longitude, lat: valid.first.latitude);
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Stack(children: [
          MapLibreMap(
            options: MapOptions(
              style: MapStyle.url('https://tiles.openfreemap.org/styles/liberty'),
              initCamera: CameraUpdate.position(center: center, zoom: valid.isEmpty ? 4 : 12),
              maxZoom: 18,
              movements: MapMovements(pitch: false, rotate: false),
            ),
            layers: valid.isEmpty ? const [] : [
              CircleLayer(
                points: valid.map((p) => Feature(
                  geometry: Point(Geographic(lon: p.longitude, lat: p.latitude)),
                )).toList(),
                color: const .literal(Color(0xFFFF5B45)),
                radius: const .literal(8),
              ),
            ],
          ),
          const Positioned(left: 8, bottom: 8, child: Text(
            '© OpenStreetMap contributors · OpenFreeMap',
            style: TextStyle(fontSize: 9, color: Colors.black87, backgroundColor: Colors.white),
          )),
        ]),
      ),
    );
  }
}
