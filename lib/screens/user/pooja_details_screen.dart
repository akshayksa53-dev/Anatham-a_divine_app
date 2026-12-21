import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/language_provider.dart';
import 'calendar_booking_screen.dart';

class PoojaDetailsScreen extends StatelessWidget {
  final PoojaModel pooja;
  const PoojaDetailsScreen({super.key, required this.pooja});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    final samagriTotal = pooja.samagriItems.fold<double>(0, (sum, s) => sum + s.price);

    return Scaffold(
      appBar: AppBar(title: Text(lang.t(pooja.poojaNameKn, pooja.poojaName))),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.sandalwoodCream,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFFDE68A)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (pooja.sanskritName.isNotEmpty)
                  Text(
                    pooja.sanskritName,
                    style: const TextStyle(
                      color: AppTheme.deepAmber,
                      fontWeight: FontWeight.w700,
                      fontSize: 12,
                    ),
                  ),
                const SizedBox(height: 6),
                Text(
                  lang.t(pooja.descriptionKn, pooja.description),
                  style: const TextStyle(fontSize: 14, color: Color(0xFF292524), height: 1.45),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    Text(
                      '${lang.t('ದೈವ', 'Deity')}: ${lang.t(pooja.deityKn, pooja.deity)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF44403C)),
                    ),
                    Text(
                      '${lang.t('ಅವಧಿ', 'Duration')}: ${lang.t(pooja.durationKn, pooja.duration)}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF44403C)),
                    ),
                    Text(
                      '${lang.t('ಮೂಲ ದಕ್ಷಿಣೆ', 'Base Dakshina')}: ₹${pooja.baseDakshina.toInt()}',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, color: AppTheme.deepAmber),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (pooja.benefits.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              lang.t('ಫಲಗಳು ಮತ್ತು ಮಹತ್ವ', 'Spiritual Benefits'),
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: pooja.benefits
                  .map((b) => Chip(label: Text(b, style: const TextStyle(fontSize: 11))))
                  .toList(),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                lang.t('ಸಂಪೂರ್ಣ ಸಾಮಗ್ರಿ ಪಟ್ಟಿ (${pooja.samagriItems.length})', 'Samagri Checklist (${pooja.samagriItems.length} items)'),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
              Text(
                '~₹${samagriTotal.toInt()}',
                style: const TextStyle(fontWeight: FontWeight.w800, color: AppTheme.emeraldAccent),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ...pooja.samagriItems.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.check_circle_outline, color: Color(0xFF059669)),
                title: Text(
                  lang.t(item.nameKn, item.name),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
                ),
                subtitle: Text(
                  '${lang.t(item.quantityKn, item.quantity)} • ${item.category}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: Text(
                  '₹${item.price.toInt()}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12),
                ),
              ),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => CalendarBookingScreen(pooja: pooja)),
            ),
            icon: const Icon(Icons.calendar_month),
            label: Text(
              lang.t('ದಿನಾಂಕ ಮತ್ತು ಹತ್ತಿರದ ಪುರೋಹಿತರನ್ನು ಆಯ್ಕೆಮಾಡಿ', 'Select Date, Time & Nearest Pandith'),
            ),
          ),
        ],
      ),
    );
  }
}
