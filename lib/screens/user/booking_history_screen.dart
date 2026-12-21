import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import 'booking_chat_screen.dart';

class BookingHistoryScreen extends StatefulWidget {
  const BookingHistoryScreen({super.key});

  @override
  State<BookingHistoryScreen> createState() => _BookingHistoryScreenState();
}

class _BookingHistoryScreenState extends State<BookingHistoryScreen> {
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingProvider>().syncFromBackend();
    });
    _refreshTimer = Timer.periodic(const Duration(seconds: 5), (_) {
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

  Color _statusBg(String s) {
    switch (s) {
      case 'confirmed':
        return const Color(0xFFD1FAE5);
      case 'completed':
        return const Color(0xFFDBEAFE);
      case 'declined':
        return const Color(0xFFFEE2E2);
      default:
        return const Color(0xFFFEF3C7);
    }
  }

  Color _statusFg(String s) {
    switch (s) {
      case 'confirmed':
        return const Color(0xFF065F46);
      case 'completed':
        return const Color(0xFF1E40AF);
      case 'declined':
        return const Color(0xFF991B1B);
      default:
        return const Color(0xFF92400E);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final userId = auth.currentUser?.id;

    final list = bookingProv.bookings
        .where((b) => userId == null || b.userId.isEmpty || b.userId == userId)
        .toList();

    if (list.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.event_note_outlined,
                  size: 48, color: Colors.grey),
              const SizedBox(height: 10),
              Text(
                lang.t('ಇನ್ನೂ ಯಾವುದೇ ಪೂಜಾ ಬುಕಿಂಗ್ ಇಲ್ಲ.',
                    'No pooja bookings yet. Select any Pooja to book!'),
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: bookingProv.syncFromBackend,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: list.length,
        itemBuilder: (context, idx) {
          final b = list[idx];
          return Card(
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
                              fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: _statusBg(b.status),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          b.status.toUpperCase(),
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _statusFg(b.status),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    '${lang.t(b.panditNameKn, b.panditName)} • ${b.bookingDate} · ${b.bookingTime}',
                    style: const TextStyle(
                        fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        '${b.place} • ',
                        style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).textTheme.bodySmall?.color),
                      ),
                      Text(
                        '₹${b.totalAmount.toInt()}',
                        style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFFB45309)),
                      ),
                    ],
                  ),
                  if (b.placeLatitude != null && b.placeLongitude != null)
                    Text(
                      'Map pin: ${b.placeLatitude!.toStringAsFixed(5)}, ${b.placeLongitude!.toStringAsFixed(5)}',
                      style:
                          const TextStyle(fontSize: 11, color: Colors.blueGrey),
                    ),
                  if (b.samagriNotes != null && b.samagriNotes!.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.sandalwoodCream,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            lang.t('ಸಾಮಗ್ರಿ, ಪರಿಕರ್ಮಿಗಳು ಮತ್ತು ಸೂಚನೆಗಳು',
                                'Samagri, Parikarmis & Instructions'),
                            style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF92400E)),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            b.samagriNotes!,
                            style: const TextStyle(
                                fontSize: 12, color: Color(0xFF78350F)),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (b.isChatAvailable) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => BookingChatScreen(
                              booking: b,
                              senderRole: 'client',
                              senderName:
                                  auth.currentUser?.name ?? b.devoteeName,
                            ),
                          ),
                        ),
                        icon: const Icon(Icons.chat_bubble_outline,
                            size: 16),
                        label: Text(lang.t(
                          b.status == 'completed'
                              ? 'ಚಾಟ್ ಇತಿಹಾಸ ವೀಕ್ಷಿಸಿ'
                              : 'ಪುರೋಹಿತರೊಂದಿಗೆ ಚಾಟ್',
                          b.status == 'completed'
                              ? 'View Chat History'
                              : 'Chat with Pandith',
                        )),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}
