import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/auth_provider.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final items = bookingProv.notifications;

    return Scaffold(
      appBar: AppBar(
        title: Text(lang.t('ಸೂಚನೆಗಳು', 'Notifications')),
        actions: [
          TextButton(
            onPressed: () => bookingProv.markAllNotificationsRead(auth.currentUser?.id ?? ''),
            child: Text(
              lang.t('ಎಲ್ಲಾ ಓದಿದೆ', 'Mark all read'),
              style: const TextStyle(color: Color(0xFFFDE68A)),
            ),
          ),
        ],
      ),
      body: items.isEmpty
          ? Center(child: Text(lang.t('ಯಾವುದೇ ಹೊಸ ಸೂಚನೆಗಳಿಲ್ಲ.', 'No notifications yet.')))
          : ListView.builder(
              itemCount: items.length,
              itemBuilder: (context, idx) {
                final n = items[idx];
                return ListTile(
                  leading: Icon(
                    n.isRead ? Icons.notifications_none : Icons.notifications_active,
                    color: AppTheme.primarySaffron,
                  ),
                  title: Text(
                    lang.t(n.titleKn, n.title),
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  subtitle: Text(lang.t(n.messageKn, n.message), style: const TextStyle(fontSize: 12.5)),
                );
              },
            ),
    );
  }
}
