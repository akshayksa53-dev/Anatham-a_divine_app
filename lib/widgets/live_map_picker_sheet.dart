import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';
import '../core/services/location_service.dart';
import '../core/theme/app_theme.dart';
import '../data/anantham_catalog.dart';
import '../models/app_models.dart';
import '../providers/language_provider.dart';

class LiveMapPickerSheet extends StatefulWidget {
  final PlaceNode initialPlace;
  const LiveMapPickerSheet({super.key, required this.initialPlace});

  @override
  State<LiveMapPickerSheet> createState() => _LiveMapPickerSheetState();
}

class _LiveMapPickerSheetState extends State<LiveMapPickerSheet> {
  late PlaceNode _selectedPlace;
  final TextEditingController _searchCtrl = TextEditingController();
  final MapController _mapController = MapController();
  bool _isLocating = false;

  @override
  void initState() {
    super.initState();
    _selectedPlace = widget.initialPlace;
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _mapController.dispose();
    super.dispose();
  }

  void _choosePlace(PlaceNode place) {
    setState(() => _selectedPlace = place);
    try {
      _mapController.move(LatLng(place.lat, place.lng), 15.0);
    } catch (_) {}
  }

  Future<void> _goToCurrentLocation() async {
    setState(() => _isLocating = true);
    try {
      final position = await LocationService.getCurrentPosition();
      if (!mounted) return;
      final place = PlaceNode(
        id: 'gps_${position.latitude}_${position.longitude}',
        name: 'Current location',
        nameKn: 'ಪ್ರಸ್ತುತ ಸ್ಥಳ',
        city: _selectedPlace.city,
        cityKn: _selectedPlace.cityKn,
        lat: position.latitude,
        lng: position.longitude,
      );
      setState(() {
        _selectedPlace = place;
      });
      try {
        _mapController.move(LatLng(position.latitude, position.longitude), 16.0);
      } catch (_) {}
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(error.toString().replaceFirst('Bad state: ', ''))),
      );
    } finally {
      if (mounted) setState(() => _isLocating = false);
    }
  }

  void _selectMapPoint(dynamic tapPosition, LatLng? point) {
    if (point == null) return;
    setState(() {
      _selectedPlace = PlaceNode(
        id: 'map_${point.latitude}_${point.longitude}',
        name: 'Selected map location',
        nameKn: 'ನಕ್ಷೆಯಲ್ಲಿ ಆಯ್ದ ಸ್ಥಳ',
        city: _selectedPlace.city,
        cityKn: _selectedPlace.cityKn,
        lat: point.latitude,
        lng: point.longitude,
      );
    });
    try {
      _mapController.move(point, _mapController.camera.zoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    final filteredPlaces = AnanthamCatalog.places.where((p) {
      final q = _searchCtrl.text.trim().toLowerCase();
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.nameKn.toLowerCase().contains(q) ||
          p.city.toLowerCase().contains(q);
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.82,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.headerDarkStart, AppTheme.headerDarkAmber],
              ),
              borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            ),
            child: Row(
              children: [
                const Icon(Icons.map_outlined, color: Color(0xFFFBBF24)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    lang.t('ಲೈವ್ ಓಪನ್‌ಸ್ಟ್ರೀಟ್ ಮ್ಯಾಪ್ ಸ್ಥಳ ಆಯ್ಕೆ',
                        'Live OpenStreetMap Location Picker'),
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16),
                  ),
                ),
                IconButton(
                  tooltip:
                      lang.t('ನನ್ನ ಪ್ರಸ್ತುತ ಸ್ಥಳ', 'Use my current location'),
                  onPressed: _isLocating ? null : _goToCurrentLocation,
                  icon: _isLocating
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.my_location, color: Colors.white),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(Icons.close, color: Colors.white),
                ),
              ],
            ),
          ),

          Expanded(
            child: Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: LatLng(_selectedPlace.lat, _selectedPlace.lng),
                    initialZoom: 14,
                    onTap: _selectMapPoint,
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.anantham.poojaservice',
                    ),
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: LatLng(_selectedPlace.lat, _selectedPlace.lng),
                          width: 50,
                          height: 50,
                          child: const Icon(
                            Icons.location_on,
                            color: Colors.red,
                            size: 40,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: Column(
                    children: [
                      Card(
                        elevation: 4,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: TextField(
                            controller: _searchCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: lang.t('ಮಂಗಳೂರು, ಉಡುಪಿ, ಬಂಟ್ವಾಳ...',
                                  'Search location in Dakshina Kannada...'),
                              icon: const Icon(Icons.search,
                                  color: Color(0xFFB45309)),
                              border: InputBorder.none,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 38,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: filteredPlaces.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 6),
                          itemBuilder: (context, i) {
                            final place = filteredPlaces[i];
                            return ChoiceChip(
                              label: Text(lang.t(place.nameKn, place.name)),
                              selected: place.id == _selectedPlace.id,
                              onSelected: (_) => _choosePlace(place),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  bottom: 12,
                  left: 12,
                  right: 12,
                  child: IgnorePointer(
                    child: Chip(
                      avatar: const Icon(Icons.touch_app_outlined),
                      label: Text(lang.t('ನಕ್ಷೆಯಲ್ಲಿ ಸ್ಥಳವನ್ನು ಟ್ಯಾಪ್ ಮಾಡಿ',
                          'Tap the map to pin your location')),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Selected Address Confirm Footer
          Container(
            padding: const EdgeInsets.all(16),
            color: const Color(0xFFFFFBEB),
            child: Column(
              children: [
                Row(
                  children: [
                    const Icon(Icons.my_location, color: Color(0xFFB45309)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.t(_selectedPlace.nameKn, _selectedPlace.name),
                            style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Color(0xFF78350F)),
                          ),
                          Text(
                            '${_selectedPlace.lat.toStringAsFixed(5)}, ${_selectedPlace.lng.toStringAsFixed(5)}',
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF92400E)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () => Navigator.pop(context, _selectedPlace),
                    icon: const Icon(Icons.check_circle_outline),
                    label: Text(lang.t(
                        'ಈ ಸ್ಥಳವನ್ನು ದೃಢೀಕರಿಸಿ', 'Confirm Map Location')),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFB45309),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
