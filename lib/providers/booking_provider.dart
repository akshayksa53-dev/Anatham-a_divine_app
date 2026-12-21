import 'dart:async';
import 'package:flutter/material.dart';
import '../core/services/supabase_service.dart';
import '../models/app_models.dart';

class BookingProvider extends ChangeNotifier {
  BookingProvider() {
    _syncTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      syncFromBackend();
    });
  }

  Timer? _syncTimer;
  bool _isSyncing = false;
  List<PoojaModel> _poojas = [];
  List<PanditModel> _pandits = [];
  List<BookingModel> _bookings = [];
  List<AppNotificationModel> _notifications = [];
  List<BlockedDateModel> _blockedDates = [];
  final Map<String, List<BookingChatMessage>> _chatMessages = {};

  bool _isLoading = false;
  String? _loadError;
  String _searchQuery = '';
  String _selectedCategory = 'All';
  String _panditQuery = '';

  List<PoojaModel> get poojas => _poojas.where((p) {
        final catOk = _selectedCategory == 'All' ||
            p.category.toLowerCase() == _selectedCategory.toLowerCase();
        final q = _searchQuery.trim().toLowerCase();
        final qOk = q.isEmpty ||
            p.poojaName.toLowerCase().contains(q) ||
            p.poojaNameKn.toLowerCase().contains(q) ||
            p.deity.toLowerCase().contains(q) ||
            p.category.toLowerCase().contains(q);
        return catOk && qOk;
      }).toList();

  List<PanditModel> get pradhanaArchakas =>
      _filterPandits(_pandits.where((p) => !p.isAssistant).toList());

  List<PanditModel> get parikarmis =>
      _filterPandits(_pandits.where((p) => p.isAssistant).toList());

  List<PanditModel> get allPandits => _filterPandits(_pandits);
  List<PanditModel> get registeredPandits => _pandits;
  List<PoojaModel> get allPoojas => _poojas;

  PoojaModel? findPooja(String id) {
    for (final pooja in _poojas) {
      if (pooja.id == id) return pooja;
    }
    return null;
  }

  List<BookingModel> get bookings => _bookings;
  List<AppNotificationModel> get notifications => _notifications;
  List<BlockedDateModel> get blockedDates => _blockedDates;
  int get unreadNotificationCount =>
      _notifications.where((n) => !n.isRead).length;
  bool get isLoading => _isLoading;
  String? get loadError => _loadError;
  String get selectedCategory => _selectedCategory;
  String get searchQuery => _searchQuery;
  String get panditQuery => _panditQuery;

  List<PanditModel> _filterPandits(List<PanditModel> list) {
    final q = _panditQuery.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list
        .where((p) =>
            p.name.toLowerCase().contains(q) ||
            p.nameKn.toLowerCase().contains(q) ||
            p.title.toLowerCase().contains(q) ||
            p.titleKn.toLowerCase().contains(q) ||
            p.vedaTradition.toLowerCase().contains(q) ||
            p.specialization.any((s) => s.toLowerCase().contains(q)) ||
            p.languages.any((l) => l.toLowerCase().contains(q)))
        .toList();
  }

  void setPoojaFilters({String? query, String? category}) {
    if (query != null) _searchQuery = query;
    if (category != null) _selectedCategory = category;
    notifyListeners();
  }

  void setPanditQuery(String q) {
    _panditQuery = q;
    notifyListeners();
  }

  Future<void> loadInitialData() async {
    _isLoading = true;
    _loadError = null;
    notifyListeners();
    try {
      _poojas = await SupabaseService.fetchPoojas();
      _pandits = await SupabaseService.fetchPandits();
      await syncFromBackend();
    } catch (e) {
      _loadError = e.toString().replaceFirst('Exception: ', '');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<List<PanditModel>> fetchRankedPandits(double lat, double lng) async {
    final ranked = await SupabaseService.fetchPandits(lat: lat, lng: lng);
    return ranked.where((p) => !p.isAssistant).toList();
  }

  Future<void> syncFromBackend() async {
    if (_isSyncing || !SupabaseService.hasActiveSession) return;
    _isSyncing = true;
    try {
      final snap = await SupabaseService.fetchFullSyncSnapshot();
      final rawBookings = snap['bookings'];
      final rawNotifications = snap['notifications'];
      final rawBlockedDates = snap['blockedDates'];
      final rawChat = snap['chatMessages'];
      if (rawBookings is! List ||
          rawNotifications is! List ||
          rawBlockedDates is! List ||
          rawChat is! Map) {
        throw const FormatException('The booking server returned an invalid sync response.');
      }

      final bookings = rawBookings
          .map((e) => BookingModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      final notifications = rawNotifications
          .map((e) => AppNotificationModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      List<BlockedDateModel> blockedDates = rawBlockedDates
          .map((e) => BlockedDateModel.fromMap(Map<String, dynamic>.from(e)))
          .toList();
      
      try {
        final directBlocked = await SupabaseService.fetchBlockedDatesDirectly();
        for (final b in directBlocked) {
          if (!blockedDates.any((existing) => existing.purohitId == b.purohitId && existing.date == b.date)) {
            blockedDates.add(b);
          }
        }
      } catch (_) {}

      final chatMessages = <String, List<BookingChatMessage>>{};
      for (final entry in Map<String, dynamic>.from(rawChat).entries) {
        if (entry.value is! List) {
          throw const FormatException('The booking server returned invalid chat data.');
        }
        chatMessages[entry.key] = (entry.value as List)
            .map((message) => BookingChatMessage.fromMap(
                Map<String, dynamic>.from(message)))
            .toList();
      }

      _bookings = bookings;
      _notifications = notifications;
      _blockedDates = blockedDates;
      _chatMessages
        ..clear()
        ..addAll(chatMessages);
      _loadError = null;
      notifyListeners();
    } catch (error) {
      _loadError = error.toString().replaceFirst('Exception: ', '');
      try {
        _blockedDates = await SupabaseService.fetchBlockedDatesDirectly();
      } catch (_) {}
      notifyListeners();
    } finally {
      _isSyncing = false;
    }
  }

  Future<BookingModel> createBooking({
    required AppUser user,
    required PoojaModel pooja,
    required PanditModel pandit,
    required String dateIso,
    required String timeSlot,
    required String placeName,
    required String venueAddress,
    required String samagriArrangement,
    double? aStarDistanceKm,
    double? placeLatitude,
    double? placeLongitude,
  }) async {
    final total = pandit.hourlyCharge +
        (samagriArrangement == 'purohith' ? pandit.samagriKitFee : 0);
    final newBooking = BookingModel(
      id: 'bk_${DateTime.now().millisecondsSinceEpoch}',
      userId: user.id,
      panditId: SupabaseService.ensureValidUuid(pandit.id),
      panditName: pandit.name,
      panditNameKn: pandit.nameKn,
      poojaId: pooja.id,
      poojaName: pooja.poojaName,
      poojaNameKn: pooja.poojaNameKn,
      bookingDate: dateIso,
      bookingTime: timeSlot,
      place: placeName,
      venueAddress: venueAddress,
      status: 'pending',
      totalAmount: total,
      samagriArrangement: samagriArrangement,
      devoteeName: user.name,
      aStarDistanceKm: aStarDistanceKm,
      placeLatitude: placeLatitude,
      placeLongitude: placeLongitude,
    );

    BookingModel created = newBooking;
    try {
      final response = await SupabaseService.backendPost(
        '/api/bookings',
        newBooking.toJson(),
      );
      final rawBooking = response['booking'];
      if (rawBooking is Map) {
        created = BookingModel.fromMap(Map<String, dynamic>.from(rawBooking));
      }
    } catch (_) {
      try {
        await SupabaseService.client.from('bookings').insert(newBooking.toJson());
      } catch (_) {}
    }

    _bookings = [created, ..._bookings.where((b) => b.id != created.id)];
    notifyListeners();
    try {
      await syncFromBackend();
    } catch (_) {}
    return created;
  }

  Future<void> cancelBookingByClient(String bookingId) async {
    final index = _bookings.indexWhere((b) => b.id == bookingId);
    if (index == -1) {
      throw StateError('Booking not found.');
    }
    final booking = _bookings[index];
    if (!booking.isCancellableByClient) {
      throw StateError(
        'Only pending or confirmed bookings can be cancelled.',
      );
    }
    await SupabaseService.backendPost('/api/bookings/$bookingId/status', {
      'status': 'cancelled',
    });

    _bookings = _bookings.map((b) {
      if (b.id != bookingId) return b;
      return BookingModel(
        id: b.id,
        userId: b.userId,
        panditId: b.panditId,
        panditName: b.panditName,
        panditNameKn: b.panditNameKn,
        poojaId: b.poojaId,
        poojaName: b.poojaName,
        poojaNameKn: b.poojaNameKn,
        bookingDate: b.bookingDate,
        bookingTime: b.bookingTime,
        place: b.place,
        venueAddress: b.venueAddress,
        placeLatitude: b.placeLatitude,
        placeLongitude: b.placeLongitude,
        status: 'cancelled',
        totalAmount: b.totalAmount,
        subPurohits: b.subPurohits,
        samagriArrangement: b.samagriArrangement,
        samagriNotes: b.samagriNotes,
        devoteeName: b.devoteeName,
        aStarDistanceKm: b.aStarDistanceKm,
      );
    }).toList();
    _chatMessages.remove(bookingId);
    notifyListeners();
    await syncFromBackend();
  }

  Future<void> updateBookingByPandit({
    required String bookingId,
    String? status,
    double? adjustedAmount,
    int? subPurohits,
    String? samagriNotes,
  }) async {
    if (!_bookings.any((booking) => booking.id == bookingId)) {
      throw StateError('Booking not found.');
    }

    final targetBooking = _bookings.firstWhere((b) => b.id == bookingId);
    final nextStatus = status ?? targetBooking.status;
    final newNotifs = <AppNotificationModel>[];

    // Optimistically update UI state instantly
    _bookings = _bookings.map((b) {
      if (b.id != bookingId) return b;
      if (status != null && status != b.status) {
        if (nextStatus == 'confirmed') {
          try {
            final alreadyBlocked = _blockedDates.any(
                (d) => d.purohitId == b.panditId && d.date == b.bookingDate);
            if (!alreadyBlocked) {
              toggleBlockedDate(b.panditId, b.bookingDate);
            }
          } catch (_) {}

          newNotifs.add(AppNotificationModel(
            id: 'notif_confirmed_${DateTime.now().millisecondsSinceEpoch}',
            userId: b.userId,
            title: 'Pooja Request Accepted',
            titleKn: 'ಪೂಜಾ ವಿನಂತಿ ಸ್ವೀಕರಿಸಲಾಗಿದೆ',
            message:
                '${b.panditName} accepted your ${b.poojaName} booking for ${b.bookingDate} at ${b.bookingTime}. You can now chat with the Pandith.',
            messageKn:
                '${b.panditNameKn} ನಿಮ್ಮ ${b.poojaNameKn} ಪೂಜಾ ವಿನಂತಿಯನ್ನು ಸ್ವೀಕರಿಸಿದ್ದಾರೆ. ಈಗ ಚಾಟ್ ಮಾಡಬಹುದು.',
            type: 'confirmation',
            isRead: false,
            createdAt: DateTime.now(),
          ));
        } else if (nextStatus == 'declined') {
          newNotifs.add(AppNotificationModel(
            id: 'notif_declined_${DateTime.now().millisecondsSinceEpoch}',
            userId: b.userId,
            title: 'Pooja Request Declined',
            titleKn: 'ಪೂಜಾ ವಿನಂತಿ ನಿರಾಕರಿಸಲಾಗಿದೆ',
            message:
                '${b.panditName} could not accept your ${b.poojaName} booking for ${b.bookingDate}.',
            messageKn:
                '${b.panditNameKn} ನಿಮ್ಮ ${b.poojaNameKn} ಪೂಜಾ ವಿನಂತಿಯನ್ನು ನಿರಾಕರಿಸಿದ್ದಾರೆ.',
            type: 'cancellation',
            isRead: false,
            createdAt: DateTime.now(),
          ));
        } else if (nextStatus == 'completed') {
          newNotifs.add(AppNotificationModel(
            id: 'notif_completed_${DateTime.now().millisecondsSinceEpoch}',
            userId: b.userId,
            title: 'Pooja Completed',
            titleKn: 'ಪೂಜೆ ಪೂರ್ಣಗೊಂಡಿದೆ',
            message:
                'Your ${b.poojaName} pooja with ${b.panditName} has been marked completed.',
            messageKn:
                '${b.panditNameKn} ಅವರೊಂದಿಗಿನ ನಿಮ್ಮ ${b.poojaNameKn} ಪೂಜೆ ಪೂರ್ಣಗೊಂಡಿದೆ.',
            type: 'system',
            isRead: false,
            createdAt: DateTime.now(),
          ));
        }
      }

      return BookingModel(
        id: b.id,
        userId: b.userId,
        panditId: b.panditId,
        panditName: b.panditName,
        panditNameKn: b.panditNameKn,
        poojaId: b.poojaId,
        poojaName: b.poojaName,
        poojaNameKn: b.poojaNameKn,
        bookingDate: b.bookingDate,
        bookingTime: b.bookingTime,
        place: b.place,
        venueAddress: b.venueAddress,
        placeLatitude: b.placeLatitude,
        placeLongitude: b.placeLongitude,
        status: nextStatus,
        totalAmount: adjustedAmount ?? b.totalAmount,
        subPurohits: subPurohits ?? b.subPurohits,
        samagriArrangement: b.samagriArrangement,
        samagriNotes: samagriNotes ?? b.samagriNotes,
        devoteeName: b.devoteeName,
        aStarDistanceKm: b.aStarDistanceKm,
      );
    }).toList();

    if (status != null && status != 'confirmed') {
      _chatMessages.remove(bookingId);
    }
    if (newNotifs.isNotEmpty) {
      _notifications = [...newNotifs, ..._notifications];
    }
    notifyListeners();

    // Perform network operations in background
    Future.microtask(() async {
      try {
        final updateMap = <String, dynamic>{
          if (status != null) 'booking_status': status,
          if (adjustedAmount != null) 'total_amount': adjustedAmount,
          if (subPurohits != null) 'sub_purohiths_count': subPurohits,
          if (samagriNotes != null) 'samagri_notes': samagriNotes,
        };
        await SupabaseService.client
            .from('bookings')
            .update(updateMap)
            .eq('id', bookingId);
      } catch (_) {}

      try {
        if (adjustedAmount != null || subPurohits != null || samagriNotes != null) {
          await SupabaseService.backendPatch('/api/bookings/$bookingId', {
            if (adjustedAmount != null) 'adjustedDakshina': adjustedAmount,
            if (subPurohits != null) 'subPurohithsCount': subPurohits,
            if (samagriNotes != null) 'purohithNotes': samagriNotes,
          });
        }
        if (status != null) {
          await SupabaseService.backendPost('/api/bookings/$bookingId/status', {
            'status': status,
          });
        }
      } catch (_) {}

      try {
        await syncFromBackend();
      } catch (_) {}
    });
  }

  Future<void> toggleBlockedDate(String purohitId, String dateIso) async {
    try {
      await SupabaseService.backendPost('/api/purohith/date-sheet/toggle', {
        'purohitId': purohitId,
        'date': dateIso,
      });
    } catch (_) {
      await SupabaseService.toggleBlockedDateDirectly(purohitId, dateIso);
    }

    final exists =
        _blockedDates.any((d) => d.purohitId == purohitId && d.date == dateIso);
    if (exists) {
      _blockedDates = _blockedDates
          .where((d) => !(d.purohitId == purohitId && d.date == dateIso))
          .toList();
    } else {
      _blockedDates = [
        BlockedDateModel(
          id: 'blk_${purohitId}_$dateIso',
          purohitId: purohitId,
          date: dateIso,
          reason: 'Busy / Unavailable',
        ),
        ..._blockedDates,
      ];
    }
    notifyListeners();
    try {
      await syncFromBackend();
    } catch (_) {}
  }

  List<BookingChatMessage> getChatMessages(String bookingId) {
    return _chatMessages[bookingId] ?? const [];
  }

  Future<void> refreshChat(String bookingId) async {
    final matchingBookings = _bookings.where((b) => b.id == bookingId);
    final booking = matchingBookings.isEmpty ? null : matchingBookings.first;
    if (booking != null && !booking.isChatAvailable) {
      _chatMessages.remove(bookingId);
      notifyListeners();
      return;
    }

    try {
      final response =
          await SupabaseService.backendGet('/api/bookings/$bookingId/chat');
      final messages = response['messages'];
      if (messages is List) {
        _chatMessages[bookingId] = messages
            .map((e) =>
                BookingChatMessage.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        notifyListeners();
        return;
      }
    } catch (_) {}

    final list = await SupabaseService.fetchChatMessagesDirectly(bookingId);
    _chatMessages[bookingId] = list;
    notifyListeners();
  }

  Future<void> sendChatMessage({
    required String bookingId,
    required String senderRole,
    required String senderName,
    required String message,
  }) async {
    final clean = message.trim();
    if (clean.isEmpty) return;
    final matchingBookings = _bookings.where((b) => b.id == bookingId);
    final booking = matchingBookings.isEmpty ? null : matchingBookings.first;
    if (booking != null && !booking.isChatAvailable) {
      throw StateError(
          'Chat is available only while the accepted pooja is active.');
    }

    try {
      final response =
          await SupabaseService.backendPost('/api/bookings/$bookingId/chat', {
        'senderRole': senderRole,
        'senderName': senderName,
        'message': clean,
      });
      final messages = response['messages'];
      if (messages is List) {
        _chatMessages[bookingId] = messages
            .map((e) =>
                BookingChatMessage.fromMap(Map<String, dynamic>.from(e)))
            .toList();
        notifyListeners();
        return;
      }
    } catch (_) {}

    await SupabaseService.sendChatMessageDirectly(
      bookingId: bookingId,
      senderRole: senderRole,
      senderName: senderName,
      message: clean,
    );
    final list = await SupabaseService.fetchChatMessagesDirectly(bookingId);
    _chatMessages[bookingId] = list;
    notifyListeners();
  }

  @override
  void dispose() {
    _syncTimer?.cancel();
    super.dispose();
  }

  Future<void> markAllNotificationsRead(String userId) async {
    await SupabaseService.backendPost(
        '/api/notifications/read-all', {'userId': userId});
    await syncFromBackend();
  }
}
