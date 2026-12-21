import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/config/auth_validation.dart';
import '../../core/services/location_service.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/auth_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/sudharshana_logo.dart';
import '../auth/login_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _updatingLocation = false;
  bool _savingProfile = false;

  Future<void> _useCurrentLocationDirectly(
    AppUser user,
    LanguageProvider lang,
  ) async {
    setState(() => _updatingLocation = true);
    try {
      final position = await LocationService.getCurrentPosition();
      if (!mounted) return;
      final address =
          '${lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳ', 'Current location')}: '
          '${position.latitude.toStringAsFixed(5)}, '
          '${position.longitude.toStringAsFixed(5)}';
      await context.read<AuthProvider>().updateClientProfile(
            name: user.name,
            mobile: user.mobile,
            address: address,
            dob: user.dob,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳವನ್ನು ಉಳಿಸಲಾಗಿದೆ', 'Current location saved'),
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            error
                .toString()
                .replaceFirst('Bad state: ', '')
                .replaceFirst('Exception: ', ''),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _updatingLocation = false);
    }
  }

  Future<void> _editClientProfile(AppUser user, LanguageProvider lang) async {
    final nameController = TextEditingController(text: user.name);
    final addressController = TextEditingController(text: user.address);
    final formKey = GlobalKey<FormState>();
    var selectedDob = DateTime.tryParse(user.dob) ?? DateTime(1995, 1, 1);

    final values = await showDialog<_ClientProfileEditValues>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(lang.t('ಪ್ರೊಫೈಲ್ ಸಂಪಾದಿಸಿ', 'Edit Profile')),
          scrollable: true,
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: nameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: lang.t('ಹೆಸರು', 'Name'),
                  ),
                  validator: (value) => value == null || value.trim().isEmpty
                      ? lang.t('ಹೆಸರು ಅಗತ್ಯವಿದೆ', 'Name is required')
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  controller: addressController,
                  textCapitalization: TextCapitalization.sentences,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: lang.t('ವಿಳಾಸ / ಸ್ಥಳ', 'Address / Location'),
                  ),
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    onPressed: () async {
                      try {
                        final position =
                            await LocationService.getCurrentPosition();
                        if (!dialogContext.mounted) return;
                        addressController.text =
                            '${lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳ', 'Current location')}: '
                            '${position.latitude.toStringAsFixed(5)}, '
                            '${position.longitude.toStringAsFixed(5)}';
                        setDialogState(() {});
                      } catch (error) {
                        if (!dialogContext.mounted) return;
                        ScaffoldMessenger.of(dialogContext).showSnackBar(
                          SnackBar(
                            content: Text(error
                                .toString()
                                .replaceFirst('Bad state: ', '')),
                          ),
                        );
                      }
                    },
                    icon: const Icon(Icons.my_location),
                    label: Text(
                      lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳ ಬಳಸಿ', 'Use current location'),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(lang.t('ಜನ್ಮ ದಿನಾಂಕ', 'Date of birth')),
                  subtitle: Text(DateFormat('d MMM yyyy').format(selectedDob)),
                  trailing: const Icon(Icons.calendar_month_outlined),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: dialogContext,
                      initialDate: selectedDob,
                      firstDate: DateTime(1900),
                      lastDate: DateTime.now(),
                    );
                    if (picked != null) {
                      setDialogState(() => selectedDob = picked);
                    }
                  },
                ),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '${lang.t('ಇಮೇಲ್', 'Email')}: ${user.email}',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(lang.t('ರದ್ದುಮಾಡಿ', 'Cancel')),
            ),
            FilledButton(
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                Navigator.pop(
                  dialogContext,
                  _ClientProfileEditValues(
                    name: nameController.text.trim(),
                    address: addressController.text.trim(),
                    dob: DateFormat('yyyy-MM-dd').format(selectedDob),
                  ),
                );
              },
              child: Text(lang.t('ಉಳಿಸಿ', 'Save')),
            ),
          ],
        ),
      ),
    );
    nameController.dispose();
    addressController.dispose();

    if (values == null || !mounted) return;
    setState(() => _savingProfile = true);
    try {
      await context.read<AuthProvider>().updateClientProfile(
            name: values.name,
            mobile: user.mobile,
            address: values.address,
            dob: values.dob,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(lang.t('ಪ್ರೊಫೈಲ್ ಉಳಿಸಲಾಗಿದೆ', 'Profile saved'))),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            '${lang.t('ಪ್ರೊಫೈಲ್ ಉಳಿಸಲು ಸಾಧ್ಯವಾಗಲಿಲ್ಲ', 'Could not save profile')}: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _savingProfile = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final lang = context.watch<LanguageProvider>();
    final user = auth.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_savingProfile) const LinearProgressIndicator(),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 28,
                          backgroundColor: isDark
                              ? const Color(0xFF451A03)
                              : const Color(0xFFFEF3C7),
                          child: Text(
                            (user?.name ?? 'D')[0].toUpperCase(),
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w900,
                              color: isDark
                                  ? const Color(0xFFFCD34D)
                                  : AppTheme.deepAmber,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                user?.name ?? 'Devotee',
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800),
                              ),
                              if ((user?.email ?? '').isNotEmpty)
                                Text(user!.email,
                                    style: const TextStyle(fontSize: 12)),
                              if ((user?.mobile ?? '').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '${lang.t('ಮೊಬೈಲ್', 'Mobile')}: ${user!.mobile}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              if ((user?.dob ?? '').isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Text(
                                    '${lang.t('ಜನ್ಮ ದಿನಾಂಕ', 'DOB')}: ${user!.dob}',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (user?.role == 'user')
                          IconButton(
                            tooltip:
                                lang.t('ಪ್ರೊಫೈಲ್ ಸಂಪಾದಿಸಿ', 'Edit profile'),
                            onPressed: () => _editClientProfile(user!, lang),
                            icon: const Icon(Icons.edit_outlined),
                          ),
                      ],
                    ),
                    if (user?.role == 'user') ...[
                      const Divider(height: 20),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(
                            Icons.location_on_outlined,
                            size: 18,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  lang.t('ನಿಮ್ಮ ಸ್ಥಳ / ವಿಳಾಸ',
                                      'Your Location / Address'),
                                  style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  (user!.address.trim().isEmpty)
                                      ? lang.t('ನಿಮ್ಮ ಸ್ಥಳವನ್ನು ಸೇರಿಸಿ',
                                          'Add your location')
                                      : user.address,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                          TextButton.icon(
                            onPressed: _updatingLocation
                                ? null
                                : () => _useCurrentLocationDirectly(user, lang),
                            icon: _updatingLocation
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2),
                                  )
                                : const Icon(Icons.my_location, size: 16),
                            label: Text(lang.t('ಪ್ರಸ್ತುತ ಸ್ಥಳ', 'Use GPS')),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        lang.t(
                          '10 ಅಂಕಿಯ ಮೊಬೈಲ್ ಸಂಖ್ಯೆ ಸ್ವರೂಪವನ್ನು ಮಾತ್ರ ಪರಿಶೀಲಿಸುತ್ತದೆ; SMS OTP ಕಾನ್ಫಿಗರ್ ಮಾಡದ ಹೊರತು ಸಂಖ್ಯೆ ದೃಢೀಕರಿಸಲ್ಪಡುವುದಿಲ್ಲ.',
                          'Note: 10-digit mobile checks format only and is not SMS-verified unless SMS OTP is configured.',
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: [
                  ListTile(
                    title: Text(lang.t('ಭಾಷೆ (ಕನ್ನಡ / English)',
                        'App Language (Kannada / English)')),
                    trailing: LanguageToggleButton(darkSurface: isDark),
                  ),
                  SwitchListTile(
                    title: Text(lang.t('ಡಾರ್ಕ್ ಥೀಮ್', 'Dark Mode')),
                    value: auth.isDarkMode,
                    onChanged: (_) => auth.toggleTheme(),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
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
              icon: const Icon(Icons.logout, color: Colors.red),
              label: Text(lang.t('ಸೈನ್ ಔಟ್', 'Sign Out'),
                  style: const TextStyle(color: Colors.red)),
            ),
          ],
        ),
      ),
    );
  }
}

class _ClientProfileEditValues {
  const _ClientProfileEditValues({
    required this.name,
    required this.address,
    required this.dob,
  });

  final String name;
  final String address;
  final String dob;
}
