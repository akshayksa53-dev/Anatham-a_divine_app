import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/language_provider.dart';

class PanditDetailsScreen extends StatelessWidget {
  final PanditModel pandit;
  const PanditDetailsScreen({super.key, required this.pandit});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Scaffold(
      appBar: AppBar(title: Text(lang.t(pandit.nameKn, pandit.name))),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF292524)
                      : AppTheme.sandalwoodCream,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFFD97706)
                        : const Color(0xFFFDE68A),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 26,
                          backgroundColor: isDark
                              ? const Color(0xFF451A03)
                              : const Color(0xFFFEF3C7),
                          child: Text(
                            pandit.name.isNotEmpty ? pandit.name[0] : 'P',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900,
                              color: isDark
                                  ? const Color(0xFFFCD34D)
                                  : AppTheme.deepAmber,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                lang.t(pandit.nameKn, pandit.name),
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w800,
                                  color:
                                      Theme.of(context).colorScheme.onSurface,
                                ),
                              ),
                              Text(
                                lang.t(pandit.titleKn, pandit.title),
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                              ),
                              Text(
                                pandit.vedaTradition,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (lang.t(pandit.bioKn, pandit.description).isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        lang.t(pandit.bioKn, pandit.description),
                        style: TextStyle(
                          fontSize: 13,
                          color: Theme.of(context).colorScheme.onSurface,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.currency_rupee,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(lang.t('ದಕ್ಷಿಣೆ', 'Ceremony Dakshina')),
                      trailing: Text('₹${pandit.hourlyCharge.toInt()}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    ListTile(
                      leading: Icon(Icons.inventory_2_outlined,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(
                          lang.t('ಸಾಮಗ್ರಿ ಕಿಟ್ ಶುಲ್ಕ', 'Samagri Kit Fee')),
                      trailing: Text('₹${pandit.samagriKitFee.toInt()}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                    ),
                    ListTile(
                      leading: Icon(Icons.translate,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(lang.t('ಭಾಷೆಗಳು', 'Languages')),
                      subtitle: Text(pandit.languages.join(', ')),
                    ),
                    ListTile(
                      leading: Icon(Icons.work_history_outlined,
                          color: Theme.of(context).colorScheme.primary),
                      title: Text(lang.t('ಅನುಭವ', 'Experience')),
                      trailing: Text(
                        '${pandit.experienceYears} ${lang.t('ವರ್ಷಗಳು', 'years')}',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              if (pandit.specialization.isNotEmpty) ...[
                Text(
                  lang.t('ವಿಶೇಷತೆಗಳು', 'Specializations'),
                  style: const TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 15),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: pandit.specialization
                      .map((s) => Chip(label: Text(s)))
                      .toList(),
                ),
                const SizedBox(height: 14),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
