import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../core/services/supabase_service.dart';
import '../../data/anantham_catalog.dart';
import '../auth/login_screen.dart';

class AdminDashboardScreen extends StatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  State<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends State<AdminDashboardScreen> {
  AdminDashboardData? _dashboard;
  String? _loadError;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _refreshDashboard());
  }

  Future<void> _refreshDashboard() async {
    if (!mounted) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final dashboard = await SupabaseService.fetchAdminDashboard();
      if (!mounted) return;
      setState(() {
        _dashboard = dashboard;
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  Future<void> _verifyPandit(PanditModel pandit) async {
    try {
      await SupabaseService.updateAdminPandit(
        pandit.id,
        const {'verifiedStatus': 'verified'},
      );
      await _refreshDashboard();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not verify Pandit profile: $error')),
        );
      }
    }
  }

  Future<void> _addNewPanditDialog() async {
    final nameCtrl = TextEditingController();
    final localityCtrl = TextEditingController(text: 'Mangaluru');
    final codeCtrl = TextEditingController();
    bool isParikarmi = false;

    final success = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Add New Pandit'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(labelText: 'Pandit Name (English / Kannada)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: localityCtrl,
                decoration: const InputDecoration(labelText: 'Locality / City'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: codeCtrl,
                keyboardType: TextInputType.number,
                maxLength: 6,
                decoration: const InputDecoration(labelText: '6-digit Login Code (optional)'),
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                title: const Text('Is Parikarmi (Assistant)?'),
                value: isParikarmi,
                onChanged: (v) => setDialogState(() => isParikarmi = v ?? false),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add Pandit'),
            ),
          ],
        ),
      ),
    );

    if (success != true || nameCtrl.text.trim().isEmpty) return;
    try {
      await SupabaseService.createAdminPandit({
        'name': nameCtrl.text.trim(),
        'nameKn': nameCtrl.text.trim(),
        'title': isParikarmi ? 'Parikarmi · Assistance Pandith' : 'Pradhana Archaka',
        'titleKn': isParikarmi ? 'ಪರಿಕರ್ಮಿ · ಸಹಾಯಕ ಪುರೋಹಿತರು' : 'ಪ್ರಧಾನ ಅರ್ಚಕರು',
        'locality': localityCtrl.text.trim(),
        'loginCode': codeCtrl.text.trim(),
        'experience': 12,
        'specialization': ['pooja-ganapathi-homa', 'pooja-satyanarayan'],
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('New Pandit added successfully!')),
      );
      await _refreshDashboard();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not add Pandit: $e')),
      );
    }
  }

  Future<void> _setAdminCode() async {
    final codeCtrl = TextEditingController();
    final success = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Set Admin Access Code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Create or update your 6-digit admin login code for future code sign-ins.'),
            const SizedBox(height: 12),
            TextField(
              controller: codeCtrl,
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(6),
              ],
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6-digit Admin Code',
                prefixIcon: Icon(Icons.key_outlined),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Save Code'),
          ),
        ],
      ),
    );
    if (success != true) return;
    final code = codeCtrl.text.trim();
    if (code.length != 6) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin code must be exactly 6 digits.')),
      );
      return;
    }
    try {
      await SupabaseService.setupAdminCode(code);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Admin access code created successfully!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not set admin code: $e')),
      );
    }
  }

  Future<void> _managePanditCode(
    PanditModel pandit, {
    required bool revoke,
  }) async {
    try {
      if (revoke) {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Revoke Pandit access code?'),
            content: Text('This will immediately disable ${pandit.name} login.'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Keep code'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Revoke'),
              ),
            ],
          ),
        );
        if (confirmed != true) return;
        await SupabaseService.revokePanditCode(pandit.id);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Access code revoked for ${pandit.name}')),
        );
        await _refreshDashboard();
      } else {
        final codeCtrl = TextEditingController();
        final success = await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Create Pandit Access Code'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Enter a custom 6-digit code for ${pandit.name}, or leave blank to auto-generate.'),
                const SizedBox(height: 12),
                TextField(
                  controller: codeCtrl,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Custom 6-digit Code (optional)',
                    prefixIcon: Icon(Icons.key_outlined),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Create Code'),
              ),
            ],
          ),
        );
        if (success != true) return;
        final customCode = codeCtrl.text.trim();
        final code = await SupabaseService.issuePanditCode(
          pandit.id,
          customCode: customCode.isNotEmpty ? customCode : null,
        );
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('Pandit access code created'),
            content: SelectableText(
              code,
              style: Theme.of(context).textTheme.headlineMedium,
              textAlign: TextAlign.center,
            ),
            actions: [
              FilledButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
      await _refreshDashboard();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not update Pandit access: $error')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    
    final providerBookings = bookingProv.bookings;
    final serverBookings = _dashboard?.bookings ?? const <BookingModel>[];
    final bookingsMap = <String, BookingModel>{};
    for (final b in serverBookings) {
      bookingsMap[b.id] = b;
    }
    for (final b in providerBookings) {
      bookingsMap[b.id] = b;
    }
    final bookings = bookingsMap.values.toList()
      ..sort((a, b) => b.bookingDate.compareTo(a.bookingDate));

    final displayPandits = (_dashboard?.pandits != null && _dashboard!.pandits.isNotEmpty)
        ? _dashboard!.pandits
        : AnanthamCatalog.allPandits;
    final totalPoojas = _dashboard?.summary.totalPoojas ?? 30;

    final clientsById = <String, BookingModel>{};
    for (final booking in bookings) {
      final clientKey =
          booking.userId.isEmpty ? booking.devoteeName : booking.userId;
      clientsById.putIfAbsent(clientKey, () => booking);
    }

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.headerDarkStart, AppTheme.headerDarkAmber],
            ),
          ),
        ),
        title: const Text('Anantham Admin Console',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        actions: [
          IconButton(
            tooltip: 'Add New Pandit',
            onPressed: _addNewPanditDialog,
            icon: const Icon(Icons.person_add, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Set Admin Access Code',
            onPressed: _setAdminCode,
            icon: const Icon(Icons.key, color: Colors.white),
          ),
          IconButton(
            tooltip: 'Refresh dashboard',
            onPressed: () async {
              await bookingProv.syncFromBackend();
              await _refreshDashboard();
            },
            icon: const Icon(Icons.sync, color: Colors.white),
          ),
          IconButton(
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
            icon: const Icon(Icons.logout, color: Colors.white),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (_isLoading) const LinearProgressIndicator(),
          if (_loadError != null)
            Card(
              child: ListTile(
                leading: const Icon(Icons.error_outline, color: Colors.red),
                title: const Text('Dashboard data could not be loaded'),
                subtitle: Text(_loadError!),
                trailing: IconButton(
                  tooltip: 'Retry loading dashboard',
                  onPressed: _refreshDashboard,
                  icon: const Icon(Icons.refresh),
                ),
              ),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Card(
                  color: AppTheme.sandalwoodCream,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('$totalPoojas',
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309))),
                        const Text('Total Poojas',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Card(
                  color: AppTheme.sandalwoodCream,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('${displayPandits.length}',
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309))),
                        const Text('Registered Pandiths',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Card(
                  color: AppTheme.sandalwoodCream,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('${bookings.length}',
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309))),
                        const Text('Bookings',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(
                child: Card(
                  color: AppTheme.sandalwoodCream,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Text('${clientsById.length}',
                            style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFFB45309))),
                        const Text('Clients with bookings',
                            style: TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ExpansionTile(
            initiallyExpanded: true,
            title: Text('Bookings (${bookings.length})',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            children: bookings.isEmpty
                ? const [ListTile(title: Text('No bookings recorded yet'))]
                : bookings
                    .map((booking) => ListTile(
                          leading: const Icon(Icons.event_note_outlined),
                          title: Text(
                              '${booking.poojaName} • ${booking.status.toUpperCase()}'),
                          subtitle: Text(
                            '${booking.devoteeName} • ${booking.panditName} • ${booking.bookingDate} ${booking.bookingTime} • ${booking.place}'
                            '${booking.placeLatitude == null || booking.placeLongitude == null ? '' : ' • ${booking.placeLatitude!.toStringAsFixed(5)}, ${booking.placeLongitude!.toStringAsFixed(5)}'}',
                          ),
                        ))
                    .toList(),
          ),
          ExpansionTile(
            title: Text('Clients with bookings (${clientsById.length})',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            children: clientsById.entries.isEmpty
                ? const [ListTile(title: Text('No client bookings yet'))]
                : clientsById.entries.map((entry) {
                    final booking = entry.value;
                    final clientBookings = bookings
                        .where((b) =>
                            (b.userId.isEmpty ? b.devoteeName : b.userId) ==
                            entry.key)
                        .length;
                    return ListTile(
                      leading: const Icon(Icons.person_outline),
                      title: Text(booking.devoteeName),
                      subtitle: Text('Bookings: $clientBookings'),
                    );
                  }).toList(),
          ),
          ExpansionTile(
            title: Text('Poojas ($totalPoojas)',
                style: const TextStyle(fontWeight: FontWeight.bold)),
            children: bookingProv.allPoojas
                .map((pooja) => ListTile(
                      leading: const Icon(Icons.temple_hindu_outlined),
                      title: Text(pooja.poojaName),
                      subtitle: Text(pooja.category),
                    ))
                .toList(),
          ),
          const SizedBox(height: 16),
          Text(
            lang.t('ನೋಂದಾಯಿತ ಪುರೋಹಿತರು (${displayPandits.length})',
                'Registered Pandiths (${displayPandits.length})'),
            style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: Theme.of(context).colorScheme.onSurface),
          ),
          const SizedBox(height: 8),
          ...displayPandits.map(
            (pandit) => Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const Icon(Icons.person_outline),
                title: Text.rich(
                  TextSpan(
                    children: [
                      WidgetSpan(
                        alignment: PlaceholderAlignment.middle,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          margin: const EdgeInsets.only(right: 8),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF3C7),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: const Color(0xFFF59E0B)),
                          ),
                          child: Text(
                            pandit.effectiveLoginCode,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF78350F),
                            ),
                          ),
                        ),
                      ),
                      TextSpan(
                        text: lang.t(pandit.nameKn, pandit.name),
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                subtitle: Text(
                    '${lang.t(pandit.titleKn, pandit.title)} • ${lang.t(pandit.localityKn, pandit.locality)}'),
                trailing: PopupMenuButton<String>(
                tooltip: 'Manage Pandit access code',
                onSelected: (action) {
                  if (action == 'verify') {
                    _verifyPandit(pandit);
                  } else {
                    _managePanditCode(pandit, revoke: action == 'revoke');
                  }
                },
                itemBuilder: (context) => [
                  if (pandit.verifiedStatus != 'verified')
                    const PopupMenuItem(
                      value: 'verify',
                      child: Text('Verify Pandit profile'),
                    ),
                  PopupMenuItem(
                    value: 'issue',
                    child: Text(pandit.hasCode ? 'Rotate access code' : 'Issue access code'),
                  ),
                  const PopupMenuItem(
                    value: 'revoke',
                    child: Text('Revoke access code'),
                  ),
                ],
                child: const Icon(Icons.more_vert),
              ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
