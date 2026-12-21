import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:anantham_app/core/config/auth_validation.dart';
import 'package:anantham_app/main.dart';
import 'package:anantham_app/models/app_models.dart';

void main() {
  test('email auth accepts valid domains and rejects malformed addresses', () {
    expect(AuthValidation.isValidEmail('devotee@example.com'), isTrue);
    expect(AuthValidation.isValidEmail('devotee@example.org'), isTrue);
    expect(AuthValidation.isValidEmail('devotee@example.co.in'), isTrue);
    expect(AuthValidation.isValidEmail('not-an-email.com'), isFalse);
  });

  test('client password login accepts a phone or valid email', () {
    expect(AuthValidation.isClientLoginIdentifier('9876543210'), isTrue);
    expect(AuthValidation.isClientLoginIdentifier('98765 43210'), isTrue);
    expect(AuthValidation.isClientLoginIdentifier('987654321'), isFalse);
    expect(AuthValidation.isClientLoginIdentifier('98765432101'), isFalse);
    expect(AuthValidation.isClientLoginIdentifier('+91 98765 43210'), isFalse);
    expect(
        AuthValidation.isClientLoginIdentifier('devotee@example.com'), isTrue);
    expect(
        AuthValidation.isClientLoginIdentifier('devotee@example.org'), isTrue);
  });

  test('Pandit access code must contain exactly six digits', () {
    expect(AuthValidation.isPanditLoginCode('123456'), isTrue);
    expect(AuthValidation.isPanditLoginCode('12345'), isFalse);
    expect(AuthValidation.isPanditLoginCode('12a456'), isFalse);
  });

  test('server booking confirmations are localized for Kannada clients', () {
    final notification = AppNotificationModel.fromMap({
      'id': 'confirmation-1',
      'user_id': 'client-1',
      'title': 'Pooja Request Accepted',
      'message': 'Your booking was accepted.',
      'notification_type': 'confirmation',
      'is_read': false,
    });

    expect(notification.titleKn, 'ಪೂಜಾ ವಿನಂತಿ ಸ್ವೀಕರಿಸಲಾಗಿದೆ');
    expect(notification.messageKn, contains('ಚಾಟ್ ಮಾಡಬಹುದು'));
  });

  test(
      'accepted booking status is treated as confirmed and respects pooja date',
      () {
    final tomorrowIso = DateTime.now()
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    final yesterdayIso = DateTime.now()
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);

    final futureBooking = BookingModel.fromMap({
      'status': 'accepted',
      'booking_date': tomorrowIso,
    });
    expect(futureBooking.status, 'confirmed');
    expect(futureBooking.isChatAvailable, isTrue);

    final pastBooking = BookingModel.fromMap({
      'status': 'confirmed',
      'booking_date': yesterdayIso,
    });
    expect(pastBooking.isChatAvailable, isFalse);

    expect(
      BookingModel.fromMap({'status': 'pending', 'booking_date': tomorrowIso})
          .isChatAvailable,
      isFalse,
    );
    expect(
      BookingModel.fromMap({'status': 'completed', 'booking_date': tomorrowIso})
          .isChatAvailable,
      isFalse,
    );
  });

  testWidgets('AnanthamApp smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const AnanthamApp());
    expect(find.byType(MaterialApp), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
