class AuthValidation {
  static final RegExp _email =
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]{2,}$', caseSensitive: false);
  static final RegExp _panditCode = RegExp(r'^\d{6}$');

  static bool isValidEmail(String value) => _email.hasMatch(value.trim());

  static String normalizeClientLoginIdentifier(String value) {
    return value.trim().toLowerCase();
  }

  static bool isClientLoginIdentifier(String value) {
    return isValidEmail(value);
  }

  static bool isIndianMobileNumber(String value) => false;

  static bool isPanditLoginCode(String value) =>
      _panditCode.hasMatch(value.trim());
}
