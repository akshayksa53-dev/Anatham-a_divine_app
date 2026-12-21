import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/services/supabase_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/sudharshana_logo.dart';
import '../auth/login_screen.dart';
import '../user/booking_chat_screen.dart';

class PanditDashboardScreen extends StatefulWidget {
  const PanditDashboardScreen({super.key});

  @override
  State<PanditDashboardScreen> createState() => _PanditDashboardScreenState();
}

class _PanditDashboardScreenState extends State<PanditDashboardScreen> {
  int _tab = 0; // 0: Requests, 1: Date Sheet
  String _filter = 'pending'; // pending | confirmed | all
  DateTime _selectedBlockedDate = DateUtils.dateOnly(DateTime.now());
  bool _isUpdatingDate = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingProvider>().syncFromBackend();
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (mounted) {
        context.read<BookingProvider>().syncFromBackend();
      }
    });
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _openGoogleMaps(
      double lat, double lng, String venueName) async {
    final url = Uri.parse(
        'https://www.google.com/maps/search/?api=1&query=$lat,$lng');
    try {
      if (await canLaunchUrl(url)) {
        await launchUrl(url, mode: LaunchMode.externalApplication);
        return;
      }
    } catch (_) {}
    try {
      final geoUrl = Uri.parse('geo:$lat,$lng?q=$lat,$lng($venueName)');
      if (await canLaunchUrl(geoUrl)) {
        await launchUrl(geoUrl, mode: LaunchMode.externalApplication);
      }
    } catch (_) {}
  }

  void _openEditSheet(BuildContext context, BookingModel b) {
    final amountCtrl =
        TextEditingController(text: b.totalAmount.toInt().toString());
    final bookingProvider = context.read<BookingProvider>();
    final pooja = bookingProvider.findPooja(b.poojaId);
    final samagriItems = pooja?.samagriItems ?? const <SamagriItemModel>[];
    final parikarmisList = bookingProvider.parikarmis;
    final selectedParikarmiIds = <String>{};

    final storedChecklist = b.samagriNotes ?? '';
    final selectedItems = <String>{
      for (final item in samagriItems)
        if (storedChecklist.contains('[x] ${item.name} — ${item.quantity}'))
          item.id,
    };
    final notesCtrl =
        TextEditingController(text: _extractPanditNotes(storedChecklist));
    int subPurohits = b.subPurohits;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: ConstrainedBox(
            constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.88),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '${b.poojaName} • ${b.devoteeName}',
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: amountCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                        labelText: 'Adjusted Total Dakshina (₹)'),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Sub-Purohits / Parikarmis: $subPurohits',
                          style: const TextStyle(fontWeight: FontWeight.w700)),
                      Row(
                        children: [
                          IconButton(
                            onPressed: subPurohits > 0
                                ? () => setSheet(() => subPurohits--)
                                : null,
                            icon: const Icon(Icons.remove_circle_outline),
                          ),
                          IconButton(
                            onPressed: () => setSheet(() => subPurohits++),
                            icon: const Icon(Icons.add_circle_outline),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (parikarmisList.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Assign Parikarmi Assistants',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    ...parikarmisList.take(5).map(
                      (p) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selectedParikarmiIds.contains(p.id),
                        onChanged: (checked) => setSheet(() {
                          final currentAmount = double.tryParse(amountCtrl.text) ?? b.totalAmount;
                          if (checked == true) {
                            selectedParikarmiIds.add(p.id);
                            subPurohits = selectedParikarmiIds.length;
                            amountCtrl.text = (currentAmount + p.assistantFee).toInt().toString();
                          } else {
                            selectedParikarmiIds.remove(p.id);
                            subPurohits = selectedParikarmiIds.length;
                            amountCtrl.text = max(0.0, currentAmount - p.assistantFee).toInt().toString();
                          }
                        }),
                        title: Text(p.name,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text('${p.title} • Fee: +₹${p.assistantFee.toInt()}',
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                  if (samagriItems.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    const Text('Samagri Checklist',
                        style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    ...samagriItems.map(
                      (item) => CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: selectedItems.contains(item.id),
                        onChanged: (checked) => setSheet(() {
                          if (checked == true) {
                            selectedItems.add(item.id);
                          } else {
                            selectedItems.remove(item.id);
                          }
                        }),
                        title: Text(item.name,
                            style: const TextStyle(
                                fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text('${item.quantity} • ${item.category}',
                            style: const TextStyle(fontSize: 11)),
                      ),
                    ),
                  ],
                  TextField(
                    controller: notesCtrl,
                    maxLines: 3,
                    decoration: const InputDecoration(
                        labelText: 'Additional Pandith Notes'),
                  ),
                  const SizedBox(height: 14),
                  ElevatedButton(
                    onPressed: () async {
                      final checklist = samagriItems
                          .map((item) =>
                              '${selectedItems.contains(item.id) ? '[x]' : '[ ]'} ${item.name} (${item.nameKn}) — ${item.quantity}')
                          .join('\n');
                      
                      final assignedParikarmis = parikarmisList
                          .where((p) => selectedParikarmiIds.contains(p.id))
                          .map((p) => '${p.name} (${p.nameKn}) • ${p.title}')
                          .toList();

                      final notes = [
                        if (assignedParikarmis.isNotEmpty)
                          'Assigned Parikarmis / ಸಹಾಯಕರು:\n• ${assignedParikarmis.join('\n• ')}',
                        if (samagriItems.isNotEmpty)
                          'Samagri Checklist / ಸಾಮಗ್ರಿ ಪಟ್ಟಿ:\n$checklist',
                        if (notesCtrl.text.trim().isNotEmpty)
                          'Pandith Instructions / ಸೂಚನೆಗಳು:\n${notesCtrl.text.trim()}',
                      ].join('\n\n');

                      try {
                        final finalAmount = double.tryParse(amountCtrl.text) ?? b.totalAmount;
                        await bookingProvider.updateBookingByPandit(
                          bookingId: b.id,
                          status: 'confirmed',
                          adjustedAmount: finalAmount,
                          subPurohits: selectedParikarmiIds.isNotEmpty ? selectedParikarmiIds.length : subPurohits,
                          samagriNotes: notes,
                        );

                        await bookingProvider.sendChatMessage(
                          bookingId: b.id,
                          senderRole: 'pandith',
                          senderName: b.panditName,
                          message: '🙏 Namaskara! ನಿಮ್ಮ ಪೂಜಾ ಬುಕಿಂಗ್ ದೃಢೀಕರಿಸಲಾಗಿದೆ. / Your booking is confirmed. Here are the details:\n\n$notes',
                        );

                        if (ctx.mounted) Navigator.pop(ctx);
                      } catch (error) {
                        if (ctx.mounted) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            SnackBar(
                                content:
                                    Text('Could not accept booking: $error')),
                          );
                        }
                      }
                    },
                    child: const Text('Confirm Booking & Publish Details'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _extractPanditNotes(String storedNotes) {
    const marker = 'Pandith notes:\n';
    final notesStart = storedNotes.indexOf(marker);
    if (notesStart >= 0) {
      return storedNotes.substring(notesStart + marker.length).trim();
    }
    return storedNotes.startsWith('Samagri checklist:') ? '' : storedNotes;
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final bookingProv = context.watch<BookingProvider>();
    final lang = context.watch<LanguageProvider>();
    final pandit = auth.unlockedPandit;
    final panditId = pandit?.id ?? '';

    final myBookings = bookingProv.bookings.where((b) {
      final matchesOwner = panditId.isEmpty ||
          b.panditId == panditId ||
          SupabaseService.ensureValidUuid(b.panditId) ==
              SupabaseService.ensureValidUuid(panditId) ||
          b.panditName == pandit?.name ||
          (pandit != null &&
              b.panditName.toLowerCase() == pandit.name.toLowerCase());
      if (!matchesOwner) return false;
      if (_filter == 'all') return true;
      return b.status == _filter;
    }).toList();

    final selectedDateIso =
        DateFormat('yyyy-MM-dd').format(_selectedBlockedDate);
    final isSelectedDateBlocked = bookingProv.blockedDates.any(
        (date) => date.purohitId == panditId && date.date == selectedDateIso);
    final myBlockedDates = bookingProv.blockedDates
        .where((date) => date.purohitId == panditId)
        .toList()
      ..sort((a, b) => a.date.compareTo(b.date));

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.headerDarkStart, AppTheme.headerDarkAmber],
            ),
          ),
        ),
        title: Row(
          children: [
            const SudharshanaLogo(size: 26, color: Color(0xFFFBBF24)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                pandit != null
                    ? lang.t(pandit.nameKn, pandit.name)
                    : lang.t('ಪುರೋಹಿತ ಪೋರ್ಟಲ್', 'Pandith Portal'),
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: LanguageToggleButton(),
          ),
          IconButton(
            onPressed: bookingProv.syncFromBackend,
            icon: const Icon(Icons.sync),
          ),
          IconButton(
            tooltip: 'Lock Portal',
            onPressed: () async {
              await auth.logout();
              if (context.mounted) {
                Navigator.pushAndRemoveUntil(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                  (_) => false,
                );
              }
            },
            icon: const Icon(Icons.lock_outline),
          ),
        ],
      ),
      body: _tab == 0
          ? ListView(
              padding: const EdgeInsets.all(16),
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment(
                        value: 'pending',
                        label: Text(lang.t('ಬಾಕಿ ಇರುವ', 'Pending'))),
                    ButtonSegment(
                        value: 'confirmed',
                        label: Text(lang.t('ದೃಢೀಕೃತ', 'Confirmed'))),
                    ButtonSegment(
                        value: 'all', label: Text(lang.t('ಎಲ್ಲಾ', 'All'))),
                  ],
                  selected: {_filter},
                  onSelectionChanged: (s) => setState(() => _filter = s.first),
                ),
                const SizedBox(height: 14),
                if (myBookings.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Text(lang.t('ಈ ವಿಭಾಗದಲ್ಲಿ ಯಾವುದೇ ಬುಕಿಂಗ್ ಇಲ್ಲ.',
                          'No bookings in this view yet.')),
                    ),
                  )
                else
                  ...myBookings.map(
                    (b) => Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    lang.t(b.poojaNameKn, b.poojaName),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800,
                                        fontSize: 15),
                                  ),
                                ),
                                Chip(
                                    label: Text(b.status.toUpperCase(),
                                        style: const TextStyle(fontSize: 10))),
                              ],
                            ),
                            Text(
                                '${lang.t('ಭಕ್ತರು', 'Client')}: ${b.devoteeName}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600)),
                            Text(
                                '${b.bookingDate} • ${b.bookingTime} • ${b.place}',
                                style: const TextStyle(fontSize: 12)),
                            Text(
                                '${b.venueAddress} • ₹${b.totalAmount.toInt()}',
                                style: const TextStyle(fontSize: 12)),
                            if (b.placeLatitude != null &&
                                b.placeLongitude != null) ...[
                              const SizedBox(height: 4),
                              InkWell(
                                onTap: () => _openGoogleMaps(
                                    b.placeLatitude!, b.placeLongitude!, b.venueAddress),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF6FF),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                        color: const Color(0xFF93C5FD)),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.map,
                                          size: 14,
                                          color: Color(0xFF1D4ED8)),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${lang.t('ಗೂಗಲ್ ಮ್ಯಾಪ್ಸ್‌ನಲ್ಲಿ ವೀಕ್ಷಿಸಿ', 'View in Google Maps')} (${b.placeLatitude!.toStringAsFixed(4)}, ${b.placeLongitude!.toStringAsFixed(4)})',
                                        style: const TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF1D4ED8)),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(height: 10),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                if (b.status == 'pending') ...[
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF16A34A),
                                      foregroundColor: Colors.white,
                                    ),
                                    onPressed: () => _openEditSheet(context, b),
                                    icon: const Icon(Icons.check_circle_outline, size: 16),
                                    label: Text(
                                        lang.t('ಬುಕಿಂಗ್ ಸ್ವೀಕರಿಸಿ', 'Accept Booking Request')),
                                  ),
                                  OutlinedButton(
                                    onPressed: () =>
                                        bookingProv.updateBookingByPandit(
                                      bookingId: b.id,
                                      status: 'declined',
                                    ),
                                    child: Text(lang.t('ನಿರಾಕರಿಸಿ', 'Decline')),
                                  ),
                                ],
                                if (b.status == 'confirmed' || b.status == 'completed') ...[
                                  if (b.isChatAvailable)
                                    FilledButton.icon(
                                      onPressed: () => Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => BookingChatScreen(
                                            booking: b,
                                            senderRole: 'pandith',
                                            senderName:
                                                pandit?.name ?? b.panditName,
                                          ),
                                        ),
                                      ),
                                      icon: const Icon(Icons.chat_bubble_outline,
                                          size: 16),
                                      label: Text(lang.t(
                                        b.status == 'completed'
                                            ? 'ಚಾಟ್ ಇತಿಹಾಸ'
                                            : 'ಭಕ್ತರೊಂದಿಗೆ ಚಾಟ್',
                                        b.status == 'completed'
                                            ? 'Chat History'
                                            : 'Chat with Client',
                                      )),
                                    ),
                                  if (b.status == 'confirmed')
                                    OutlinedButton(
                                      onPressed: () =>
                                          bookingProv.updateBookingByPandit(
                                        bookingId: b.id,
                                        status: 'completed',
                                      ),
                                      child: Text(
                                          lang.t('ಪೂರ್ಣಗೊಂಡಿದೆ', 'Complete')),
                                    ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            )
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        color: AppTheme.sandalwoodCream,
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month,
                                color: AppTheme.deepAmber),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    lang.t('ಲಭ್ಯತಾ ಕ್ಯಾಲೆಂಡರ್',
                                        'Availability calendar'),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF451A03),
                                    ),
                                  ),
                                  Text(
                                    lang.t('ತಡೆಹಾಕಲು ದಿನಾಂಕ ಆಯ್ಕೆಮಾಡಿ',
                                        'Select a date to block or open'),
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF78350F),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Chip(
                              avatar: const Icon(Icons.event_busy, size: 16),
                              label: Text('${myBlockedDates.length}'),
                              visualDensity: VisualDensity.compact,
                            ),
                          ],
                        ),
                      ),
                      CalendarDatePicker(
                        initialDate: _selectedBlockedDate,
                        firstDate: DateUtils.dateOnly(DateTime.now()),
                        lastDate: DateUtils.dateOnly(
                          DateTime.now().add(const Duration(days: 365)),
                        ),
                        onDateChanged: (date) => setState(
                          () => _selectedBlockedDate = DateUtils.dateOnly(date),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              isSelectedDateBlocked
                                  ? Icons.event_busy
                                  : Icons.event_available,
                              color: isSelectedDateBlocked
                                  ? AppTheme.sacredCrimson
                                  : AppTheme.emeraldAccent,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    DateFormat('EEEE, d MMM yyyy')
                                        .format(_selectedBlockedDate),
                                    style: const TextStyle(
                                        fontWeight: FontWeight.w800),
                                  ),
                                  Text(
                                    isSelectedDateBlocked
                                        ? lang.t('ಕಾರ್ಯನಿರತ ದಿನ',
                                            'Unavailable all day')
                                        : lang.t('ಪೂಜೆಗೆ ಲಭ್ಯ',
                                            'Available for bookings'),
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: isSelectedDateBlocked
                                          ? AppTheme.sacredCrimson
                                          : AppTheme.emeraldAccent,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: panditId.isEmpty || _isUpdatingDate
                                ? null
                                : () async {
                                    setState(() => _isUpdatingDate = true);
                                    try {
                                      await bookingProv.toggleBlockedDate(
                                        panditId,
                                        selectedDateIso,
                                      );
                                    } catch (error) {
                                      if (context.mounted) {
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                                'Could not update date: $error'),
                                          ),
                                        );
                                      }
                                    } finally {
                                      if (mounted) {
                                        setState(() => _isUpdatingDate = false);
                                      }
                                    }
                                  },
                            icon: _isUpdatingDate
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Icon(isSelectedDateBlocked
                                    ? Icons.lock_open
                                    : Icons.event_busy),
                            label: Text(isSelectedDateBlocked
                                ? lang.t(
                                    'ಲಭ್ಯತೆಗೆ ತೆರೆಯಿರಿ', 'Mark as available')
                                : lang.t('ದಿನಾಂಕ ತಡೆಹಾಕಿ', 'Block this date')),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                () {
                  final bookingsOnSelectedDate = bookingProv.bookings
                      .where((b) =>
                          (panditId.isEmpty ||
                              b.panditId == panditId ||
                              b.panditName == pandit?.name) &&
                          b.bookingDate == selectedDateIso)
                      .toList();
                  if (bookingsOnSelectedDate.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 16),
                      Text(
                        lang.t('ಈ ದಿನಾಂಕದ ಪೂಜಾ ನಿಗದಿಗಳು',
                            'Scheduled Bookings on this date'),
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 8),
                      ...bookingsOnSelectedDate.map(
                        (b) => Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: const Icon(Icons.event_available,
                                color: AppTheme.deepAmber),
                            title: Text(lang.t(b.poojaNameKn, b.poojaName),
                                style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text(
                                '${b.bookingTime} • ${b.devoteeName} • ${b.place}'),
                            trailing: Chip(
                              label: Text(
                                b.status.toUpperCase(),
                                style: const TextStyle(fontSize: 10),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                }(),
                if (myBlockedDates.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    lang.t('ತಡೆಹಾಕಿದ ದಿನಾಂಕಗಳು', 'Blocked dates'),
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: myBlockedDates
                        .map((date) => ActionChip(
                              avatar: const Icon(Icons.event_busy, size: 16),
                              label: Text(date.date),
                              onPressed: () {
                                final parsedDate = DateTime.tryParse(date.date);
                                if (parsedDate != null) {
                                  setState(() => _selectedBlockedDate =
                                      DateUtils.dateOnly(parsedDate));
                                }
                              },
                            ))
                        .toList(),
                  ),
                ],
              ],
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.inbox_outlined),
            label: lang.t('ವಿನಂತಿಗಳು', 'Requests'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.calendar_today_outlined),
            label: lang.t('ದಿನಾಂಕ ಪಟ್ಟಿ', 'Date Sheet'),
          ),
        ],
      ),
    );
  }
}
