# Anantham – Smart Digital Assistant for Pooja Services

A Flutter/Dart Material 3 app with Provider state management, Kannada/English runtime language switching, Supabase Auth and data access, and an authenticated Express API for booking and chat synchronization.

## Quick start

1. Install Flutter and the Android SDK, then open this folder in Android Studio.
2. Configure the Android Maps key in `android/local.properties` as `MY_GOOGLE_MAPS_API_KEY=...` if using Google Maps.
3. Run `flutter pub get`, then `flutter run` on an emulator or Android device.
4. The Android emulator uses `http://10.0.2.2:3000` for the local backend. Configure a deployed HTTPS API under **Profile → Backend Sync Server URL** for a physical device or production.
5. For Supabase schema, Brevo SMTP email OTP, backend secrets, and release signing setup, see [DEPLOYMENT_GUIDE.md](DEPLOYMENT_GUIDE.md).

Build the release APK with `flutter build apk --release`. Output: `build/app/outputs/flutter-apk/app-release.apk`.
