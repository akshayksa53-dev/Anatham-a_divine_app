import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/pooja_card.dart';
import '../../widgets/sudharshana_logo.dart';
import 'booking_history_screen.dart';
import 'notifications_screen.dart';
import 'pandit_list_screen.dart';
import 'pooja_details_screen.dart';
import 'profile_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  BookingProvider? _observedBookingProvider;
  final Set<String> _shownConfirmationIds = {};

  void _showAddressPicker(
      BuildContext context, AuthProvider auth, LanguageProvider lang) {
    final addressCtrl =
        TextEditingController(text: auth.currentUser?.address ?? '');
    bool fetchingGps = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(
              20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                lang.t('ವಿಳಾಸ ಆಯ್ಕೆಮಾಡಿ (Amazon ಶೈಲಿ)',
                    'Choose Delivery Location'),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: fetchingGps
                    ? null
                    : () async {
                        setSheet(() => fetchingGps = true);
                        try {
                          final pos =
                              await LocationService.getCurrentPosition();
                          final gpsAddr =
                              'GPS Location (${pos.latitude.toStringAsFixed(4)}, ${pos.longitude.toStringAsFixed(4)})';
                          addressCtrl.text = gpsAddr;
                          await auth.updateClientProfile(
                            name: auth.currentUser?.name ?? 'Devotee',
                            mobile: auth.currentUser?.mobile ?? '',
                            address: gpsAddr,
                            dob: auth.currentUser?.dob ?? '1995-01-01',
                          );
                          if (ctx.mounted) {
                            Navigator.pop(ctx);
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(lang.t(
                                      'ಪ್ರಸ್ತುತ ಸ್ಥಳ ನವೀಕರಿಸಲಾಗಿದೆ!',
                                      'Current location updated successfully!'))),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                  content: Text(
                                      'Could not get current location: $e')),
                            );
                          }
                        } finally {
                          if (ctx.mounted) setSheet(() => fetchingGps = false);
                        }
                      },
                icon: fetchingGps
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.my_location, color: AppTheme.deepAmber),
                label: Text(
                  fetchingGps
                      ? lang.t(
                          'ಸ್ಥಳ ಪಡೆಯಲಾಗುತ್ತಿದೆ...', 'Fetching GPS Location...')
                      : lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳ ಬಳಸಿ (GPS)',
                          'Use Current Location (GPS)'),
                ),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  side: const BorderSide(color: AppTheme.deepAmber),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: addressCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText:
                      lang.t('ಕೈಯಿಂದ ವಿಳಾಸ ನಮೂದಿಸಿ', 'Enter Address Manually'),
                  hintText: lang.t('ಮನೆ ನಂ., ರಸ್ತೆ, ಊರು...',
                      'Door no., street, locality...'),
                ),
              ),
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: () async {
                  final newAddr = addressCtrl.text.trim();
                  if (newAddr.isEmpty) return;
                  await auth.updateClientProfile(
                    name: auth.currentUser?.name ?? 'Devotee',
                    mobile: auth.currentUser?.mobile ?? '',
                    address: newAddr,
                    dob: auth.currentUser?.dob ?? '1995-01-01',
                  );
                  if (ctx.mounted) {
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                          content: Text(lang.t('ವಿಳಾಸ ನವೀಕರಿಸಲಾಗಿದೆ!',
                              'Address updated successfully!'))),
                    );
                  }
                },
                child: Text(lang.t('ವಿಳಾಸ ಉಳಿಸಿ', 'Save Address')),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = context.read<BookingProvider>();
    if (identical(provider, _observedBookingProvider)) return;

    _observedBookingProvider?.removeListener(_showBookingConfirmations);
    _observedBookingProvider = provider;
    _shownConfirmationIds.addAll(
      provider.notifications
          .where((notification) => notification.type == 'confirmation')
          .map((notification) => notification.id),
    );
    provider.addListener(_showBookingConfirmations);
  }

  void _showBookingConfirmations() {
    final provider = _observedBookingProvider;
    if (!mounted || provider == null) return;

    for (final notification in provider.notifications) {
      if (notification.type != 'confirmation' ||
          notification.isRead ||
          !_shownConfirmationIds.add(notification.id)) {
        continue;
      }
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final lang = context.read<LanguageProvider>();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(lang.t(notification.messageKn, notification.message)),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _observedBookingProvider?.removeListener(_showBookingConfirmations);
    super.dispose();
  }

  static const List<String> _categories = [
    'All',
    'Homa & Deva',
    'Vrata & Katha',
    'Samskara',
    'Shanti & Parihara',
    'Griha & Vastu',
  ];

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final bookings = context.watch<BookingProvider>();
    final lang = context.watch<LanguageProvider>();
    final userAddress = auth.currentUser?.address.trim() ?? '';

    final poojaTab = RefreshIndicator(
      onRefresh: bookings.loadInitialData,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              InkWell(
                onTap: () => _showAddressPicker(context, auth, lang),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppTheme.sandalwoodCream,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFF59E0B)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on,
                          color: AppTheme.deepAmber, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              lang.t('ವಿಳಾಸ / ಸ್ಥಳ ತಲುಪಿಸಿ',
                                  'Deliver to / Location'),
                              style: const TextStyle(
                                  fontSize: 10,
                                  color: Color(0xFF78350F),
                                  fontWeight: FontWeight.bold),
                            ),
                            Text(
                              userAddress.isEmpty
                                  ? lang.t('ನಿಮ್ಮ ವಿಳಾಸ ಆಯ್ಕೆಮಾಡಿ',
                                      'Select your address / location')
                                  : userAddress,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 13,
                                  color: Color(0xFF451A03),
                                  fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                      const Icon(Icons.keyboard_arrow_down,
                          color: Color(0xFF78350F)),
                    ],
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      AppTheme.headerDarkStart,
                      AppTheme.headerDarkAmber
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${lang.t('ನಮಸ್ಕಾರ', 'Namaskara')}, ${auth.currentUser?.name ?? lang.t('ಭಕ್ತರು', 'Devotee')}',
                      style: const TextStyle(
                        color: Color(0xFFFDE68A),
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      lang.t(
                        'ವೈದಿಕ ಪೂಜೆಗಳು, ಸಾಮಗ್ರಿ ಪಟ್ಟಿ ಹಾಗೂ ದಕ್ಷಿಣ ಕನ್ನಡದ ದೃಢೀಕೃತ ಪುರೋಹಿತರು',
                        'Sacred Poojas with Samagri checklists & Verified Pandiths across Dakshina Kannada',
                      ),
                      style:
                          const TextStyle(color: Colors.white70, fontSize: 12),
                    ),
                    if (userAddress.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on_outlined,
                            size: 14,
                            color: Color(0xFFFBBF24),
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              '${lang.t('ನಿಮ್ಮ ಸ್ಥಳ', 'Your location')}: $userAddress',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Color(0xFFFEF3C7),
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
              TextField(
                decoration: InputDecoration(
                  hintText: lang.t('ಪೂಜೆ ಹುಡುಕಿ (ಗಣಪತಿ, ಸತ್ಯನಾರಾಯಣ...)',
                      'Search poojas (Ganapathi, Satyanarayana...)'),
                  prefixIcon: const Icon(Icons.search),
                ),
                onChanged: (v) => bookings.setPoojaFilters(query: v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 38,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _categories.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final cat = _categories[i];
                    final selected = bookings.selectedCategory == cat;
                    return ChoiceChip(
                      label: Text(cat == 'All' ? lang.t('ಎಲ್ಲಾ', 'All') : cat),
                      selected: selected,
                      onSelected: (_) =>
                          bookings.setPoojaFilters(category: cat),
                    );
                  },
                ),
              ),
              const SizedBox(height: 14),
              if (bookings.isLoading && bookings.poojas.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (bookings.loadError != null && bookings.poojas.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 32),
                  child: Column(
                    children: [
                      Text(bookings.loadError!, textAlign: TextAlign.center),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: bookings.loadInitialData,
                        icon: const Icon(Icons.refresh),
                        label: Text(lang.t('ಮರುಪ್ರಯತ್ನಿಸಿ', 'Retry')),
                      ),
                    ],
                  ),
                )
              else if (bookings.poojas.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 36),
                  child: Center(
                    child: Text(
                      lang.t(
                        'ನಿಮ್ಮ ಹುಡುಕಾಟಕ್ಕೆ ಸರಿಹೊಂದುವ ಪೂಜೆಗಳು ಕಂಡುಬಂದಿಲ್ಲ.',
                        'No poojas match your search or category filter.',
                      ),
                    ),
                  ),
                )
              else
                ...bookings.poojas.map(
                  (pooja) => PoojaCard(
                    pooja: pooja,
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => PoojaDetailsScreen(pooja: pooja)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );

    final pages = [
      poojaTab,
      const PanditListScreen(),
      const BookingHistoryScreen(),
      const ProfileScreen(),
    ];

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
            const SudharshanaLogo(size: 28, color: Color(0xFFFBBF24)),
            const SizedBox(width: 8),
            Text(
              lang.t('ಅನಂತಂ', 'Anantham'),
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18),
            ),
          ],
        ),
        actions: [
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: LanguageToggleButton(),
          ),
          IconButton(
            onPressed: auth.toggleTheme,
            icon: Icon(auth.isDarkMode ? Icons.light_mode : Icons.dark_mode),
          ),
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const NotificationsScreen()),
            ),
            icon: Badge.count(
              count: bookings.unreadNotificationCount,
              isLabelVisible: bookings.unreadNotificationCount > 0,
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
        ],
      ),
      body: pages[_tab],
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) => setState(() => _tab = i),
        destinations: [
          NavigationDestination(
            icon: const Icon(Icons.local_fire_department_outlined),
            label: lang.t('ಪೂಜೆಗಳು', 'Poojas'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outline),
            label: lang.t('ಪುರೋಹಿತರು', 'Pandiths'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.event_note_outlined),
            label: lang.t('ಬುಕಿಂಗ್', 'Bookings'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.person_outline),
            label: lang.t('ಪ್ರೊಫೈಲ್', 'Profile'),
          ),
        ],
      ),
    );
  }
}
