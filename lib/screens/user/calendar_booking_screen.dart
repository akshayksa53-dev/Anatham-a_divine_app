import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../data/anantham_catalog.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/live_map_picker_sheet.dart';

class CalendarBookingScreen extends StatefulWidget {
  final PoojaModel pooja;
  final PanditModel? initialPandit;
  const CalendarBookingScreen({
    super.key,
    required this.pooja,
    this.initialPandit,
  });

  @override
  State<CalendarBookingScreen> createState() => _CalendarBookingScreenState();
}

class _CalendarBookingScreenState extends State<CalendarBookingScreen> {
  DateTime _selectedDate = DateTime.now().add(const Duration(days: 1));
  String _selectedSlot = '08:30 AM';
  PlaceNode _selectedPlace = AnanthamCatalog.places.first;
  String? _selectedPanditId;
  String _samagriMode = 'self';
  bool _submitting = false;
  final _addressCtrl = TextEditingController();

  static const List<String> _slots = [
    '06:30 AM',
    '07:30 AM',
    '08:30 AM',
    '10:00 AM',
    '04:30 PM',
    '06:00 PM',
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialPandit != null) {
      _selectedPanditId = widget.initialPandit!.id;
    }
  }

  @override
  void dispose() {
    _addressCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final dateIso = DateFormat('yyyy-MM-dd').format(_selectedDate);

    final blockedIds = bookingProv.blockedDates
        .where((b) => b.date == dateIso)
        .map((b) => b.purohitId)
        .toSet();

    final availablePandits = bookingProv.pradhanaArchakas
        .where((p) => !blockedIds.contains(p.id))
        .toList();

    final ranked = LocationService.rankNearestPandits(
      userLat: _selectedPlace.lat,
      userLng: _selectedPlace.lng,
      pandits: availablePandits.isNotEmpty
          ? availablePandits
          : bookingProv.pradhanaArchakas,
    );

    if (_selectedPanditId == null) {
      if (widget.initialPandit != null) {
        _selectedPanditId = widget.initialPandit!.id;
      } else if (ranked.isNotEmpty) {
        _selectedPanditId = ranked.first.pandit.id;
      }
    }

    List<PanditMatchResult> displayRanked = ranked;
    if (widget.initialPandit != null) {
      final exists = ranked.any((m) => m.pandit.id == widget.initialPandit!.id);
      if (!exists) {
        displayRanked = [
          PanditMatchResult(
            pandit: widget.initialPandit!,
            distanceKm: 0.0,
            estimatedMinutes: 15,
            aStarScore: 0.0,
            isNearest: true,
          ),
          ...ranked,
        ];
      }
    }

    final chosenMatch =
        displayRanked.where((m) => m.pandit.id == _selectedPanditId).toList();
    final selectedPandit = chosenMatch.isNotEmpty
        ? chosenMatch.first.pandit
        : (displayRanked.isNotEmpty ? displayRanked.first.pandit : null);
    final selectedDistance =
        chosenMatch.isNotEmpty ? chosenMatch.first.distanceKm : null;

    return Scaffold(
      appBar: AppBar(
          title:
              Text(lang.t(widget.pooja.poojaNameKn, widget.pooja.poojaName))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading:
                  const Icon(Icons.calendar_month, color: AppTheme.deepAmber),
              title: Text(lang.t('ಪೂಜಾ ದಿನಾಂಕ', 'Pooja Date')),
              subtitle:
                  Text(DateFormat('EEEE, dd MMM yyyy').format(_selectedDate)),
              trailing: TextButton(
                onPressed: _pickDate,
                child: Text(lang.t('ಬದಲಾಯಿಸಿ', 'Change')),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _selectedSlot,
            decoration: InputDecoration(
                labelText: lang.t('ಮುಹೂರ್ತ ಸಮಯ', 'Preferred Muhurtha Slot')),
            items: _slots
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setState(() => _selectedSlot = v ?? '08:30 AM'),
          ),
          const SizedBox(height: 12),
          Builder(
            builder: (context) {
              final allPlaceNodes = <PlaceNode>[...AnanthamCatalog.places];
              if (!allPlaceNodes.any((p) => p.id == _selectedPlace.id)) {
                allPlaceNodes.insert(0, _selectedPlace);
              }
              return DropdownButtonFormField<String>(
                value: allPlaceNodes.any((p) => p.id == _selectedPlace.id)
                    ? _selectedPlace.id
                    : allPlaceNodes.first.id,
                decoration: InputDecoration(
                    labelText: lang.t('ಸ್ಥಳ / ಊರು (A* ದೂರ)',
                        'Your Locality (Dakshina Kannada A*)')),
                items: allPlaceNodes
                    .map((n) => DropdownMenuItem(
                        value: n.id, child: Text(lang.t(n.nameKn, n.name))))
                    .toList(),
                onChanged: (id) {
                  final next =
                      allPlaceNodes.where((p) => p.id == id).toList();
                  if (next.isNotEmpty) {
                    setState(() {
                      _selectedPlace = next.first;
                      _selectedPanditId = null;
                      _addressCtrl.text =
                          lang.t(_selectedPlace.nameKn, _selectedPlace.name);
                    });
                  }
                },
              );
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () async {
              final pickedPlace = await showModalBottomSheet<PlaceNode>(
                context: context,
                isScrollControlled: true,
                backgroundColor: Colors.transparent,
                builder: (_) =>
                    LiveMapPickerSheet(initialPlace: _selectedPlace),
              );
              if (pickedPlace != null) {
                setState(() {
                  _selectedPlace = pickedPlace;
                  _selectedPanditId = null;
                  _addressCtrl.text =
                      '${lang.t(pickedPlace.nameKn, pickedPlace.name)} (${pickedPlace.lat.toStringAsFixed(4)}, ${pickedPlace.lng.toStringAsFixed(4)})';
                });
              }
            },
            icon: Icon(
              Icons.map,
              color: Theme.of(context).colorScheme.primary,
            ),
            label: Text(
              lang.t('📍 ಲೈವ್ ಗೂಗಲ್ ಮ್ಯಾಪ್ ಮೂಲಕ ಸ್ಥಳ ಆಯ್ಕೆ ಮಾಡಿ',
                  '📍 Select Location on Live Google Map'),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: const BorderSide(color: Color(0xFFF59E0B)),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _addressCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: lang.t('ಮನೆ / ಸ್ಥಳದ ವಿಳಾಸ', 'Pooja Venue Address'),
              hintText: lang.t('ಮನೆ ನಂ., ರಸ್ತೆ, ಹತ್ತಿರದ ಗುರುತು...',
                  'Door no., street, landmark...'),
            ),
          ),
          const SizedBox(height: 14),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(
                  value: 'self',
                  label:
                      Text(lang.t('ನಾನೇ ಸಾಮಗ್ರಿ ತರುತ್ತೇನೆ', 'Self Samagri'))),
              ButtonSegment(
                  value: 'purohith',
                  label: Text(
                      lang.t('ಪುರೋಹಿತರೇ ಸಾಮಗ್ರಿ ತರಲಿ', 'Pandith Samagri Kit'))),
            ],
            selected: {_samagriMode},
            onSelectionChanged: (s) => setState(() => _samagriMode = s.first),
          ),
          const SizedBox(height: 16),
          Text(
            lang.t('ಹತ್ತಿರದ ದೃಢೀಕೃತ ಪುರೋಹಿತರು (A* ಶ್ರೇಣಿ)',
                'Nearest Available Pandiths (A* Ranked)'),
            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
          ),
          const SizedBox(height: 8),
          ...displayRanked.take(8).map(
                (match) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: RadioListTile<String>(
                    value: match.pandit.id,
                    groupValue: _selectedPanditId,
                    title: Row(
                      children: [
                        Expanded(
                          child: Text(
                            lang.t(match.pandit.nameKn, match.pandit.name),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 14),
                          ),
                        ),
                        if (match.isNearest)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFD1FAE5),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              lang.t('ಹತ್ತಿರ', 'A* Nearest'),
                              style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF065F46)),
                            ),
                          ),
                      ],
                    ),
                    subtitle: Text(
                      '₹${match.pandit.hourlyCharge.toInt()}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    onChanged: (v) => setState(() => _selectedPanditId = v),
                  ),
                ),
              ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: (_submitting ||
                    selectedPandit == null ||
                    auth.currentUser == null)
                ? null
                : () async {
                    setState(() => _submitting = true);
                    final messenger = ScaffoldMessenger.of(context);
                    try {
                      final createdBooking = await bookingProv.createBooking(
                        user: auth.currentUser!,
                        pooja: widget.pooja,
                        pandit: selectedPandit,
                        dateIso: dateIso,
                        timeSlot: _selectedSlot,
                        placeName:
                            lang.t(_selectedPlace.nameKn, _selectedPlace.name),
                        venueAddress: _addressCtrl.text.trim().isEmpty
                            ? lang.t(_selectedPlace.nameKn, _selectedPlace.name)
                            : _addressCtrl.text.trim(),
                        samagriArrangement: _samagriMode,
                        aStarDistanceKm: selectedDistance,
                        placeLatitude: _selectedPlace.lat,
                        placeLongitude: _selectedPlace.lng,
                      );
                      if (!mounted) return;
                      _showBookingSuccessDialog(
                          context, createdBooking, selectedPandit, lang);
                    } catch (error) {
                      if (!mounted) return;
                      messenger.showSnackBar(
                        SnackBar(content: Text('Booking failed: $error')),
                      );
                    } finally {
                      if (mounted) setState(() => _submitting = false);
                    }
                  },
            child: Text(
              _submitting
                  ? lang.t('ದೃಢೀಕರಿಸಲಾಗುತ್ತಿದೆ...', 'Submitting...')
                  : lang.t('ಪೂಜಾ ಬುಕಿಂಗ್ ದೃಢೀಕರಿಸಿ', 'Confirm Pooja Booking'),
            ),
          ),
        ],
      ),
    );
  }

  void _showBookingSuccessDialog(BuildContext context, BookingModel booking,
      PanditModel pandit, LanguageProvider lang) {
    showGeneralDialog(
      context: context,
      barrierDismissible: false,
      barrierColor: Colors.black54,
      transitionDuration: const Duration(milliseconds: 400),
      pageBuilder: (ctx, anim1, anim2) => const SizedBox.shrink(),
      transitionBuilder: (ctx, anim, secondaryAnim, child) {
        final scale = Tween<double>(begin: 0.8, end: 1.0).animate(
          CurvedAnimation(parent: anim, curve: Curves.easeOutBack),
        );
        final fade = Tween<double>(begin: 0.0, end: 1.0).animate(
          CurvedAnimation(parent: anim, curve: Curves.easeIn),
        );
        return FadeTransition(
          opacity: fade,
          child: ScaleTransition(
            scale: scale,
            child: AlertDialog(
              backgroundColor: const Color(0xFFFFFBEB),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
                side: const BorderSide(color: Color(0xFFF59E0B), width: 2),
              ),
              contentPadding: const EdgeInsets.all(24),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFFF59E0B), Color(0xFFB45309)],
                      ),
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: Colors.amber.withOpacity(0.4),
                          blurRadius: 16,
                          spreadRadius: 4,
                        ),
                      ],
                    ),
                    child:
                        const Icon(Icons.check, color: Colors.white, size: 40),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    lang.t('🙏 ಧನ್ಯವಾದಗಳು!', 'Thank You for Booking!'),
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w900,
                      color: Color(0xFF451A03),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    lang.t(
                      'ನಿಮ್ಮ ಪೂಜಾ ವಿನಂತಿ ಯಶಸ್ವಿಯಾಗಿ ಸಲ್ಲಿಸಲಾಗಿದೆ. ಪುರೋಹಿತರು ಶೀಘ್ರದಲ್ಲೇ ದೃಢೀಕರಿಸಲಿದ್ದಾರೆ.',
                      'Your pooja booking request has been submitted successfully. The Pandith will review and confirm shortly.',
                    ),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 13, color: Color(0xFF78350F)),
                  ),
                  const SizedBox(height: 18),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFFDE68A)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          lang.t(widget.pooja.poojaNameKn,
                              widget.pooja.poojaName),
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                            color: Color(0xFF1C1917),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lang.t('ಪುರೋಹಿತರು', 'Pandith')}: ${pandit.name}',
                          style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF78350F)),
                        ),
                        Text(
                          '${booking.bookingDate} • ${booking.bookingTime}',
                          style: const TextStyle(
                              fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFB45309),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);
                      },
                      child: Text(
                        lang.t(
                            'ಮುಖಪುಟಕ್ಕೆ ಹಿಂತಿರುಗಿ', 'Return to Dashboard'),
                        style: const TextStyle(
                            fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
