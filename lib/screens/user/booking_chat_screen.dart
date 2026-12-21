import 'dart:async';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';

class BookingChatScreen extends StatefulWidget {
  final BookingModel booking;
  final String senderRole; // 'client' | 'pandith'
  final String senderName;

  const BookingChatScreen({
    super.key,
    required this.booking,
    required this.senderRole,
    required this.senderName,
  });

  @override
  State<BookingChatScreen> createState() => _BookingChatScreenState();
}

class _BookingChatScreenState extends State<BookingChatScreen> {
  final _msgCtrl = TextEditingController();
  final _scrollCtrl = ScrollController();
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<BookingProvider>().refreshChat(widget.booking.id);
    });
    _pollTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      if (mounted) {
        context.read<BookingProvider>().refreshChat(widget.booking.id);
      }
    });
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    _msgCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();
    try {
      await context.read<BookingProvider>().sendChatMessage(
            bookingId: widget.booking.id,
            senderRole: widget.senderRole,
            senderName: widget.senderName,
            message: text,
          );
    } catch (error) {
      if (!mounted) return;
      _msgCtrl.text = text;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Message could not be sent: $error')),
      );
      return;
    }
    if (_scrollCtrl.hasClients) {
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent + 80,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final lang = context.watch<LanguageProvider>();
    final messages = bookingProv.getChatMessages(widget.booking.id);
    final matchingBookings = bookingProv.bookings
        .where((booking) => booking.id == widget.booking.id);
    final currentBooking =
        matchingBookings.isEmpty ? widget.booking : matchingBookings.first;
    final chatAvailable = currentBooking.isChatAvailable;
    final partnerName = widget.senderRole == 'client'
        ? lang.t(widget.booking.panditNameKn, widget.booking.panditName)
        : widget.booking.devoteeName;

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(partnerName,
                style:
                    const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
            Text(
              '${lang.t(widget.booking.poojaNameKn, widget.booking.poojaName)} • ${widget.booking.bookingDate}',
              style: const TextStyle(fontSize: 11, color: Color(0xFFFDE68A)),
            ),
          ],
        ),
      ),
      body: chatAvailable
          ? Column(
              children: [
                Expanded(
                  child: messages.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              lang.t(
                                'ಬುಕಿಂಗ್ ದೃಢೀಕರಿಸಲಾಗಿದೆ! ಸಾಮಗ್ರಿ ಮತ್ತು ಸಮಯದ ಬಗ್ಗೆ ನೇರವಾಗಿ ಮಾತನಾಡಿ.',
                                'Booking confirmed! Start chatting directly about arrival timing, sankalpa, or samagri.',
                              ),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: Colors.grey),
                            ),
                          ),
                        )
                      : ListView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.all(14),
                          itemCount: messages.length,
                          itemBuilder: (context, idx) {
                            final m = messages[idx];
                            final isMe = m.senderRole == widget.senderRole;
                            final timeStr = DateFormat('hh:mm a').format(
                              DateTime.fromMillisecondsSinceEpoch(m.timestamp),
                            );

                            return Align(
                              alignment: isMe
                                  ? Alignment.centerRight
                                  : Alignment.centerLeft,
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                constraints: BoxConstraints(
                                  maxWidth:
                                      MediaQuery.of(context).size.width * 0.78,
                                ),
                                decoration: BoxDecoration(
                                  color: isMe
                                      ? AppTheme.deepAmber
                                      : const Color(0xFFE7E5E4),
                                  borderRadius: BorderRadius.circular(16),
                                ),
                                child: Column(
                                  crossAxisAlignment: isMe
                                      ? CrossAxisAlignment.end
                                      : CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${m.senderName} • $timeStr',
                                      style: TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: isMe
                                            ? const Color(0xFFFEF3C7)
                                            : const Color(0xFF57534E),
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      m.message,
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        color: isMe
                                            ? Colors.white
                                            : const Color(0xFF1C1917),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
                currentBooking.status == 'completed'
                    ? Container(
                        padding: const EdgeInsets.all(14),
                        color: const Color(0xFFFFFBEB),
                        child: Text(
                          lang.t(
                            'ಈ ಪೂಜೆ ಪೂರ್ಣಗೊಂಡಿದೆ. ಚಾಟ್ ಇತಿಹಾಸವು ಮಾತ್ರ ಲಭ್ಯವಿದೆ.',
                            'This pooja is completed. Chat history is view-only.',
                          ),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF92400E)),
                        ),
                      )
                    : SafeArea(
                        top: false,
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 8, 10),
                          decoration: BoxDecoration(
                            color: Theme.of(context).cardColor,
                            border: const Border(
                              top: BorderSide(color: Color(0xFFE7E5E4)),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: TextField(
                                  controller: _msgCtrl,
                                  onSubmitted: (_) => _send(),
                                  decoration: InputDecoration(
                                    hintText: lang.t(
                                        'ಸಂದೇಶ ಬರೆಯಿರಿ...', 'Type a message...'),
                                    isDense: true,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              IconButton.filled(
                                style: IconButton.styleFrom(
                                  backgroundColor: AppTheme.deepAmber,
                                ),
                                onPressed: _send,
                                icon: const Icon(Icons.send,
                                    color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                      ),
              ],
            )
          : Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  lang.t(
                    'ಪೂಜೆ ಪೂರ್ಣಗೊಂಡಿದೆ. ಈ ಚಾಟ್ ಮುಚ್ಚಲಾಗಿದೆ.',
                    'The pooja is complete. This chat is closed.',
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
    );
  }
}
