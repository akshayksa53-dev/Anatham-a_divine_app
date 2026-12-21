import '../core/config/pandit_codes_map.dart';

class PlaceNode {
  final String id;
  final String name;
  final String nameKn;
  final String city;
  final String cityKn;
  final double lat;
  final double lng;

  const PlaceNode({
    required this.id,
    required this.name,
    required this.nameKn,
    required this.city,
    required this.cityKn,
    required this.lat,
    required this.lng,
  });
}

class SamagriItemModel {
  final String id;
  final String name;
  final String nameKn;
  final String quantity;
  final String quantityKn;
  final String category;
  final double price;
  final bool optional;
  final String? notes;
  final String? notesKn;

  const SamagriItemModel({
    required this.id,
    required this.name,
    required this.nameKn,
    required this.quantity,
    required this.quantityKn,
    required this.category,
    this.price = 40,
    this.optional = false,
    this.notes,
    this.notesKn,
  });

  factory SamagriItemModel.fromDynamic(dynamic raw) {
    if (raw is Map) {
      final m = Map<String, dynamic>.from(raw);
      return SamagriItemModel(
        id: m['id']?.toString() ??
            DateTime.now().millisecondsSinceEpoch.toString(),
        name: m['name']?.toString() ?? 'Samagri Item',
        nameKn: m['nameKn']?.toString() ?? m['name']?.toString() ?? 'ಸಾಮಗ್ರಿ',
        quantity: m['quantity']?.toString() ?? '1 set',
        quantityKn: m['quantityKn']?.toString() ??
            m['quantity']?.toString() ??
            '1 ಸೆಟ್',
        category: m['category']?.toString() ?? 'General Base Kit',
        price: ((m['price'] ?? 40) as num).toDouble(),
        optional: m['optional'] == true,
        notes: m['notes']?.toString(),
        notesKn: m['notesKn']?.toString(),
      );
    }
    final text = raw?.toString() ?? 'Samagri Item';
    return SamagriItemModel(
      id: text,
      name: text,
      nameKn: text,
      quantity: '1 set',
      quantityKn: '1 ಸೆಟ್',
      category: 'General Base Kit',
      price: 40,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'nameKn': nameKn,
        'quantity': quantity,
        'quantityKn': quantityKn,
        'category': category,
        'price': price,
        'optional': optional,
        'notes': notes,
        'notesKn': notesKn,
      };
}

class AppUser {
  final String id;
  final String name;
  final String email;
  final String mobile;
  final String dob;
  final String address;
  final String role; // 'user' | 'pandit' | 'admin'
  final List<String> favoritePanditIds;

  const AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.mobile,
    this.dob = '1995-01-01',
    required this.address,
    this.role = 'user',
    this.favoritePanditIds = const [],
  });

  factory AppUser.fromMap(Map<String, dynamic> map) {
    return AppUser(
      id: map['id']?.toString() ?? '',
      name: map['name']?.toString() ?? 'Devotee',
      email: map['email']?.toString() ?? '',
      mobile: (map['mobile'] ?? map['phone'])?.toString() ?? '',
      dob: map['dob']?.toString() ?? '1995-01-01',
      address: map['address']?.toString() ?? 'Dakshina Kannada, Karnataka',
      role: map['role']?.toString() ?? 'user',
      favoritePanditIds: List<String>.from(
        map['favorite_pandits'] ?? map['favoritePurohithIds'] ?? const [],
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'mobile': mobile,
        'dob': dob,
        'address': address,
        'role': role,
        'favorite_pandits': favoritePanditIds,
      };
}

class PanditModel {
  final String id;
  final String userId;
  final String name;
  final String nameKn;
  final String title;
  final String titleKn;
  final String vedaTradition;
  final int experienceYears;
  final List<String> specialization;
  final List<String> languages;
  final String description;
  final String bioKn;
  final double hourlyCharge;
  final double assistantFee;
  final double samagriKitFee;
  final double ratings;
  final int reviewCount;
  final String verifiedStatus;
  final String locality;
  final String localityKn;
  final double latitude;
  final double longitude;
  final String availability;
  final String availabilityKn;
  final bool isAssistant;
  final bool isNearest;
  final bool hasCode;
  final bool codeEnabled;
  final DateTime? codeUpdatedAt;
  final String loginCode;

  String get effectiveLoginCode {
    if (loginCode.isNotEmpty) return loginCode;
    return PanditCodesMap.getCode(name, nameKn) ?? '628760';
  }

  const PanditModel({
    required this.id,
    required this.userId,
    required this.name,
    required this.nameKn,
    required this.title,
    required this.titleKn,
    this.vedaTradition = 'Vedic Sampradaya',
    required this.experienceYears,
    required this.specialization,
    this.languages = const ['Sanskrit', 'Kannada', 'Tulu', 'English'],
    required this.description,
    this.bioKn = '',
    required this.hourlyCharge,
    this.assistantFee = 850,
    this.samagriKitFee = 700,
    required this.ratings,
    required this.reviewCount,
    required this.verifiedStatus,
    this.locality = '',
    this.localityKn = '',
    this.latitude = 12.8886,
    this.longitude = 74.856,
    this.availability = 'Available today',
    this.availabilityKn = 'ಇಂದು ಲಭ್ಯವಿದ್ದಾರೆ',
    this.isAssistant = false,
    this.isNearest = false,
    this.hasCode = false,
    this.codeEnabled = false,
    this.codeUpdatedAt,
    this.loginCode = '',
  });

  factory PanditModel.fromMap(Map<String, dynamic> map) {
    final desc = map['description']?.toString() ?? '';
    final rawName = map['name']?.toString() ??
        (map['users'] is Map ? map['users']['name']?.toString() : null) ??
        'Vedic Pandit';
    final nameKnStr = map['nameKn']?.toString() ?? rawName;
    final isParikarmi = desc.toLowerCase().contains('parikarmi');
    final resolvedCode = map['loginCode']?.toString() ??
        PanditCodesMap.getCode(rawName, nameKnStr) ??
        '628760';

    return PanditModel(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? map['userId']?.toString() ?? '',
      name: rawName,
      nameKn: nameKnStr,
      title: map['title']?.toString() ??
          (isParikarmi ? 'Parikarmi · Assistance Pandith' : 'Pradhana Archaka'),
      titleKn: map['titleKn']?.toString() ??
          (isParikarmi ? 'ಪರಿಕರ್ಮಿ · ಸಹಾಯಕ ಪುರೋಹಿತರು' : 'ಪ್ರಧಾನ ಅರ್ಚಕರು'),
      vedaTradition: map['vedaTradition']?.toString() ?? 'Vedic Sampradaya',
      experienceYears: ((map['experience'] ?? 10) as num).toInt(),
      specialization: List<String>.from(map['specialization'] ?? const []),
      description: desc,
      bioKn: map['bioKn']?.toString() ?? desc,
      hourlyCharge: ((map['hourly_charge'] ?? map['hourlyCharge'] ?? 2100) as num).toDouble(),
      assistantFee: ((map['assistantFee'] ?? 850) as num).toDouble(),
      samagriKitFee: ((map['samagriKitFee'] ?? 700) as num).toDouble(),
      ratings: ((map['ratings'] ?? 4.8) as num).toDouble(),
      reviewCount: ((map['review_count'] ?? map['reviewCount'] ?? 120) as num).toInt(),
      verifiedStatus: map['verified_status']?.toString() ?? 'verified',
      locality: map['locality']?.toString() ?? '',
      localityKn: map['localityKn']?.toString() ?? map['locality']?.toString() ?? '',
      latitude: ((map['latitude'] ?? 12.8886) as num).toDouble(),
      longitude: ((map['longitude'] ?? 74.856) as num).toDouble(),
      isAssistant: isParikarmi,
      isNearest: map['is_nearest'] == true,
      hasCode: map['has_code'] == true,
      codeEnabled: map['code_enabled'] == true,
      codeUpdatedAt: DateTime.tryParse(map['code_updated_at']?.toString() ?? ''),
      loginCode: resolvedCode,
    );
  }
}

class PoojaModel {
  final String id;
  final String poojaName;
  final String poojaNameKn;
  final String sanskritName;
  final String deity;
  final String deityKn;
  final String description;
  final String descriptionKn;
  final String duration;
  final String durationKn;
  final String category;
  final String categoryKn;
  final List<String> benefits;
  final List<String> auspiciousDates;
  final List<SamagriItemModel> samagriItems;
  final double baseDakshina;

  const PoojaModel({
    required this.id,
    required this.poojaName,
    required this.poojaNameKn,
    this.sanskritName = '',
    this.deity = 'Vedic Deity',
    this.deityKn = 'ವೈದಿಕ ದೈವ',
    required this.description,
    this.descriptionKn = '',
    required this.duration,
    this.durationKn = '',
    required this.category,
    this.categoryKn = '',
    required this.benefits,
    required this.auspiciousDates,
    required this.samagriItems,
    required this.baseDakshina,
  });

  factory PoojaModel.fromMap(Map<String, dynamic> map) {
    final rawSamagri = map['samagri_items'] ?? map['samagriList'] ?? const [];
    final parsedSamagri = (rawSamagri is List)
        ? rawSamagri.map((e) => SamagriItemModel.fromDynamic(e)).toList()
        : <SamagriItemModel>[];

    return PoojaModel(
      id: map['id']?.toString() ?? '',
      poojaName: (map['pooja_name'] ?? map['title'])?.toString() ?? '',
      poojaNameKn: (map['pooja_name_kn'] ?? map['titleKn'] ?? map['pooja_name'])
              ?.toString() ??
          '',
      sanskritName: map['sanskritName']?.toString() ?? '',
      deity: map['deity']?.toString() ?? 'Vedic Deity',
      deityKn: map['deityKn']?.toString() ?? 'ವೈದಿಕ ದೈವ',
      description: map['description']?.toString() ?? '',
      descriptionKn: map['descriptionKn']?.toString() ??
          map['description']?.toString() ??
          '',
      duration: map['duration']?.toString() ?? '90 mins',
      durationKn: map['durationKn']?.toString() ??
          map['duration']?.toString() ??
          '90 ನಿಮಿಷ',
      category: map['category']?.toString() ?? 'Homa & Deva',
      categoryKn: map['categoryKn']?.toString() ??
          map['category']?.toString() ??
          'ಹೋಮ ಮತ್ತು ದೈವ',
      benefits: List<String>.from(map['benefits'] ?? const []),
      auspiciousDates: List<String>.from(map['auspicious_dates'] ?? const []),
      samagriItems: parsedSamagri,
      baseDakshina:
          ((map['base_dakshina'] ?? map['price'] ?? 1500) as num).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'pooja_name': poojaName,
        'pooja_name_kn': poojaNameKn,
        'sanskritName': sanskritName,
        'deity': deity,
        'deityKn': deityKn,
        'description': description,
        'descriptionKn': descriptionKn,
        'duration': duration,
        'durationKn': durationKn,
        'category': category,
        'categoryKn': categoryKn,
        'benefits': benefits,
        'auspicious_dates': auspiciousDates,
        'samagri_items': samagriItems.map((e) => e.toJson()).toList(),
        'base_dakshina': baseDakshina,
      };
}

class BookingModel {
  final String id;
  final String userId;
  final String panditId;
  final String panditName;
  final String panditNameKn;
  final String poojaId;
  final String poojaName;
  final String poojaNameKn;
  final String bookingDate;
  final String bookingTime;
  final String place;
  final String venueAddress;
  final double? placeLatitude;
  final double? placeLongitude;
  final String status; // pending | confirmed | completed | declined
  final double totalAmount;
  final int subPurohits;
  final String samagriArrangement;
  final String? samagriNotes;
  final String devoteeName;
  final double? aStarDistanceKm;

  const BookingModel({
    required this.id,
    required this.userId,
    required this.panditId,
    required this.panditName,
    this.panditNameKn = '',
    required this.poojaId,
    required this.poojaName,
    this.poojaNameKn = '',
    required this.bookingDate,
    required this.bookingTime,
    this.place = 'Mangaluru, Dakshina Kannada',
    required this.venueAddress,
    this.placeLatitude,
    this.placeLongitude,
    required this.status,
    required this.totalAmount,
    this.subPurohits = 0,
    this.samagriArrangement = 'self',
    this.samagriNotes,
    this.devoteeName = 'Devotee',
    this.aStarDistanceKm,
  });

  bool get isChatAvailable {
    return status == 'confirmed' || status == 'completed';
  }
  bool get isCancellableByClient =>
      status == 'pending' || status == 'confirmed';

  static bool canTransition({
    required String role,
    required String currentStatus,
    required String nextStatus,
  }) {
    final normalizedCurrent =
        currentStatus == 'accepted' || currentStatus == 'approved'
            ? 'confirmed'
            : currentStatus;
    final normalizedNext =
        nextStatus == 'accepted' ? 'confirmed' : nextStatus;

    if (role == 'user') {
      return normalizedNext == 'cancelled' &&
          (normalizedCurrent == 'pending' || normalizedCurrent == 'confirmed');
    }
    if (role == 'pandit') {
      if (normalizedCurrent == 'pending') {
        return normalizedNext == 'confirmed' || normalizedNext == 'declined';
      }
      if (normalizedCurrent == 'confirmed') {
        return normalizedNext == 'completed';
      }
      return false;
    }
    if (role == 'admin') {
      if (normalizedCurrent == 'pending') {
        return normalizedNext == 'confirmed' ||
            normalizedNext == 'declined' ||
            normalizedNext == 'cancelled';
      }
      if (normalizedCurrent == 'confirmed') {
        return normalizedNext == 'completed' || normalizedNext == 'cancelled';
      }
      return false;
    }
    return false;
  }

  factory BookingModel.fromMap(Map<String, dynamic> map) {
    final sankalp = map['sankalpDetails'];
    final rawStatus = (map['booking_status'] ?? map['status'] ?? 'pending')
        .toString()
        .toLowerCase();
    final devName = map['devoteeName']?.toString() ??
        (sankalp is Map ? sankalp['devoteeName']?.toString() : null) ??
        'Devotee';

    final pId =
        map['pandit_id']?.toString() ?? map['purohitId']?.toString() ?? '';
    List<String>? catalogDetails;
    if (pId.isNotEmpty) {
      catalogDetails = PanditCodesMap.getDetailsForId(pId);
    }

    String rawPanditName = map['pandit_name']?.toString() ??
        map['purohitName']?.toString() ??
        map['panditName']?.toString() ??
        catalogDetails?.first ??
        '';
    if (rawPanditName.isEmpty ||
        rawPanditName == 'Vedic Pandith' ||
        rawPanditName == 'Vedic Pandit') {
      rawPanditName = catalogDetails?.first ?? 'Ravishankar Bhat';
    }

    final rawPanditNameKn = map['purohitNameKn']?.toString() ??
        map['panditNameKn']?.toString() ??
        (catalogDetails != null && catalogDetails.length > 1
            ? catalogDetails[1]
            : null) ??
        rawPanditName;

    return BookingModel(
      id: map['id']?.toString() ?? '',
      userId: map['user_id']?.toString() ?? map['userId']?.toString() ?? '',
      panditId: pId,
      panditName: rawPanditName,
      panditNameKn: rawPanditNameKn,
      poojaId: map['pooja_id']?.toString() ?? map['poojaId']?.toString() ?? '',
      poojaName: map['pooja_name']?.toString() ??
          map['poojaTitle']?.toString() ??
          'Pooja Ceremony',
      poojaNameKn: map['poojaTitleKn']?.toString() ??
          map['pooja_name']?.toString() ??
          map['poojaTitle']?.toString() ??
          'ವೈದಿಕ ಪೂಜೆ',
      bookingDate:
          map['booking_date']?.toString() ?? map['date']?.toString() ?? '',
      bookingTime: map['booking_time']?.toString() ??
          map['time']?.toString() ??
          '08:30 AM',
      place: map['place']?.toString() ?? 'Dakshina Kannada',
      venueAddress:
          map['venue_address']?.toString() ?? map['address']?.toString() ?? '',
      placeLatitude: num.tryParse(
        (map['placeLatitude'] ?? map['place_latitude'] ?? '').toString(),
      )?.toDouble(),
      placeLongitude: num.tryParse(
        (map['placeLongitude'] ?? map['place_longitude'] ?? '').toString(),
      )?.toDouble(),
      status: rawStatus == 'accepted' || rawStatus == 'approved'
          ? 'confirmed'
          : rawStatus,
      totalAmount: ((map['adjustedDakshina'] ??
              map['totalDakshina'] ??
              map['total_amount'] ??
              2100) as num)
          .toDouble(),
      subPurohits:
          ((map['sub_purohits'] ?? map['subPurohithsCount'] ?? 0) as num)
              .toInt(),
      samagriArrangement:
          (map['samagri_arrangement'] ?? map['samagriArrangement'])
                  ?.toString() ??
              'self',
      samagriNotes: (map['samagri_notes'] ?? map['purohithNotes'])?.toString(),
      devoteeName: devName,
      aStarDistanceKm: (map['aStarDistanceKm'] as num?)?.toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'userId': userId,
        'purohitId': panditId,
        'purohitName': panditName,
        'purohitNameKn': panditNameKn,
        'poojaId': poojaId,
        'poojaTitle': poojaName,
        'poojaTitleKn': poojaNameKn,
        'date': bookingDate,
        'time': bookingTime,
        'place': place,
        'address': venueAddress,
        if (placeLatitude != null) 'placeLatitude': placeLatitude,
        if (placeLongitude != null) 'placeLongitude': placeLongitude,
        'status': status,
        'totalDakshina': totalAmount,
        'adjustedDakshina': totalAmount,
        'subPurohithsCount': subPurohits,
        'samagriArrangement': samagriArrangement,
        'purohithNotes': samagriNotes,
        'sankalpDetails': {'devoteeName': devoteeName},
        if (aStarDistanceKm != null) 'aStarDistanceKm': aStarDistanceKm,
      };
}

class BookingChatMessage {
  final String id;
  final String bookingId;
  final String senderRole; // 'client' | 'pandith'
  final String senderName;
  final String message;
  final int timestamp;

  const BookingChatMessage({
    required this.id,
    required this.bookingId,
    required this.senderRole,
    required this.senderName,
    required this.message,
    required this.timestamp,
  });

  factory BookingChatMessage.fromMap(Map<String, dynamic> map) {
    final rawRole = (map['senderRole']?.toString() ??
            map['sender_role']?.toString() ??
            'client')
        .toLowerCase();
    final role = (rawRole.contains('pandit') ||
            rawRole.contains('pandith') ||
            rawRole.contains('purohit') ||
            rawRole.contains('admin'))
        ? 'pandith'
        : 'client';
    final rawName = map['senderName']?.toString() ??
        map['sender_name']?.toString() ??
        'User';

    final rawTime = map['timestamp'] ?? map['created_at'];
    int parsedTime;
    if (rawTime is int) {
      parsedTime = rawTime;
    } else if (rawTime is num) {
      parsedTime = rawTime.toInt();
    } else if (rawTime is String) {
      parsedTime = DateTime.tryParse(rawTime)?.millisecondsSinceEpoch ??
          DateTime.now().millisecondsSinceEpoch;
    } else {
      parsedTime = DateTime.now().millisecondsSinceEpoch;
    }

    return BookingChatMessage(
      id: map['id']?.toString() ?? '',
      bookingId: map['bookingId']?.toString() ??
          map['booking_id']?.toString() ??
          '',
      senderRole: role,
      senderName: rawName,
      message: map['message']?.toString() ?? '',
      timestamp: parsedTime,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'bookingId': bookingId,
        'senderRole': senderRole,
        'senderName': senderName,
        'message': message,
        'timestamp': timestamp,
      };
}

class AppNotificationModel {
  final String id;
  final String userId;
  final String title;
  final String titleKn;
  final String message;
  final String messageKn;
  final String type;
  final bool isRead;
  final DateTime createdAt;

  const AppNotificationModel({
    required this.id,
    this.userId = '',
    required this.title,
    this.titleKn = '',
    required this.message,
    this.messageKn = '',
    required this.type,
    required this.isRead,
    required this.createdAt,
  });

  factory AppNotificationModel.fromMap(Map<String, dynamic> map) {
    final title = map['title']?.toString() ?? '';
    final message = map['message']?.toString() ?? '';
    final type =
        (map['notification_type'] ?? map['notificationType'])?.toString() ??
            'system';
    return AppNotificationModel(
      id: map['id']?.toString() ?? '',
      userId: (map['user_id'] ?? map['userId'])?.toString() ?? '',
      title: title,
      titleKn: map['titleKn']?.toString() ??
          (title == 'Pooja Request Accepted'
              ? 'ಪೂಜಾ ವಿನಂತಿ ಸ್ವೀಕರಿಸಲಾಗಿದೆ'
              : title),
      message: message,
      messageKn: map['messageKn']?.toString() ??
          (type == 'confirmation'
              ? 'ನಿಮ್ಮ ಪೂಜಾ ವಿನಂತಿಯನ್ನು ಪುರೋಹಿತರು ಸ್ವೀಕರಿಸಿದ್ದಾರೆ. ಈಗ ಚಾಟ್ ಮಾಡಬಹುದು.'
              : message),
      type: type,
      isRead: (map['is_read'] ?? map['isRead'] ?? false) == true,
      createdAt: DateTime.tryParse(map['created_at']?.toString() ??
              map['createdAt']?.toString() ??
              '') ??
          DateTime.now(),
    );
  }
}

class BlockedDateModel {
  final String id;
  final String purohitId;
  final String date;
  final String reason;

  const BlockedDateModel({
    required this.id,
    required this.purohitId,
    required this.date,
    required this.reason,
  });

  factory BlockedDateModel.fromMap(Map<String, dynamic> map) {
    return BlockedDateModel(
      id: map['id']?.toString() ?? '',
      purohitId: map['purohitId']?.toString() ??
          map['purohit_id']?.toString() ??
          map['pandit_id']?.toString() ??
          '',
      date: map['date']?.toString() ?? '',
      reason: map['reason']?.toString() ?? 'Busy / Unavailable',
    );
  }
}

class AdminSummary {
  final int totalBookings;
  final Map<String, int> byStatus;
  final int totalPandits;
  final int verifiedPandits;
  final int totalPoojas;
  final int totalClients;

  const AdminSummary({
    required this.totalBookings,
    required this.byStatus,
    required this.totalPandits,
    required this.verifiedPandits,
    required this.totalPoojas,
    required this.totalClients,
  });

  factory AdminSummary.fromMap(Map<String, dynamic> map) {
    final rawByStatus = map['byStatus'];
    final parsedStatus = <String, int>{
      'pending': 0,
      'confirmed': 0,
      'completed': 0,
      'declined': 0,
      'cancelled': 0,
    };
    if (rawByStatus is Map) {
      for (final entry in rawByStatus.entries) {
        parsedStatus[entry.key.toString()] =
            ((entry.value ?? 0) as num).toInt();
      }
    }
    return AdminSummary(
      totalBookings: ((map['totalBookings'] ?? 0) as num).toInt(),
      byStatus: parsedStatus,
      totalPandits: ((map['totalPandits'] ?? 0) as num).toInt(),
      verifiedPandits: ((map['verifiedPandits'] ?? 0) as num).toInt(),
      totalPoojas: ((map['totalPoojas'] ?? 0) as num).toInt(),
      totalClients: ((map['totalClients'] ?? 0) as num).toInt(),
    );
  }
}

class AdminDashboardData {
  final AdminSummary summary;
  final List<BookingModel> bookings;
  final List<PanditModel> pandits;

  const AdminDashboardData({
    required this.summary,
    required this.bookings,
    required this.pandits,
  });

  factory AdminDashboardData.fromMap(Map<String, dynamic> map) {
    final rawSummary = map['summary'] is Map
        ? Map<String, dynamic>.from(map['summary'])
        : <String, dynamic>{};
    final rawBookings = map['bookings'] is List
        ? (map['bookings'] as List)
            .map((e) => BookingModel.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : <BookingModel>[];
    final rawPandits = map['pandits'] is List
        ? (map['pandits'] as List)
            .map((e) => PanditModel.fromMap(Map<String, dynamic>.from(e)))
            .toList()
        : <PanditModel>[];
    return AdminDashboardData(
      summary: AdminSummary.fromMap(rawSummary),
      bookings: rawBookings,
      pandits: rawPandits,
    );
  }
}
