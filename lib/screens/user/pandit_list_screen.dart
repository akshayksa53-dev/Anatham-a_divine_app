import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../../core/theme/app_theme.dart';
import '../../models/app_models.dart';
import '../../providers/booking_provider.dart';
import '../../providers/language_provider.dart';
import '../../widgets/pandit_card.dart';
import 'calendar_booking_screen.dart';
import 'pandit_details_screen.dart';

class PanditListScreen extends StatefulWidget {
  const PanditListScreen({super.key});

  @override
  State<PanditListScreen> createState() => _PanditListScreenState();
}

class _PanditListScreenState extends State<PanditListScreen> {
  bool _showParikarmis = false;
  DateTime _filterDate = DateTime.now();

  Future<void> _pickFilterDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _filterDate,
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 180)),
    );
    if (picked != null) {
      setState(() => _filterDate = picked);
    }
  }

  void _selectPoojaForPandit(BuildContext context, PanditModel pandit) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Consumer2<BookingProvider, LanguageProvider>(
        builder: (ctx, bookingProv, lang, _) {
          final poojas = bookingProv.poojas;
          return Padding(
            padding: EdgeInsets.fromLTRB(
                20, 20, 20, MediaQuery.of(ctx).viewInsets.bottom + 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.75),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '${lang.t('ಪೂಜೆಯನ್ನು ಆಯ್ಕೆ ಮಾಡಿ', 'Select Pooja')} - ${lang.t(pandit.nameKn, pandit.name)}',
                      style: const TextStyle(
                          fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 12),
                    ListView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: poojas.length,
                      itemBuilder: (context, idx) {
                        final pooja = poojas[idx];
                        return ListTile(
                          leading: const Icon(Icons.temple_hindu,
                              color: AppTheme.primarySaffron),
                          title: Text(lang.t(pooja.poojaNameKn, pooja.poojaName)),
                          subtitle: Text(
                              '${pooja.duration} • ₹${pooja.baseDakshina.toInt()}'),
                          onTap: () {
                            Navigator.pop(ctx);
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => CalendarBookingScreen(
                                  pooja: pooja,
                                  initialPandit: pandit,
                                ),
                              ),
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bookingProv = context.watch<BookingProvider>();
    final lang = context.watch<LanguageProvider>();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dateIso = DateFormat('yyyy-MM-dd').format(_filterDate);
    final blockedIds = bookingProv.blockedDates
        .where((b) => b.date == dateIso)
        .map((b) => b.purohitId)
        .toSet();

    final baseList =
        _showParikarmis ? bookingProv.parikarmis : bookingProv.pradhanaArchakas;
    final list = baseList.where((p) => !blockedIds.contains(p.id)).toList();

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 900),
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Expanded(
                  child: Text(
                    _showParikarmis
                        ? lang.t('ಪರಿಕರ್ಮಿಗಳು (ಸಹಾಯಕರು)',
                            'Parikarmigalu (Assistants)')
                        : lang.t('ಪ್ರಧಾನ ಅರ್ಚಕರು (ಪುರೋಹಿತರು)',
                            'Pradhana Archakaru (Purohithas)'),
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
                Text(
                  '${list.length}',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: isDark
                        ? const Color(0xFFFCD34D)
                        : const Color(0xFF78350F),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              _showParikarmis
                  ? lang.t('ದಕ್ಷಿಣ ಕನ್ನಡದ ಅನುಭವಿ ಪರಿಕರ್ಮಿಗಳು',
                      'Verified Parikarmis serving Dakshina Kannada')
                  : lang.t('ದಕ್ಷಿಣ ಕನ್ನಡದ ದೃಢೀಕೃತ ಪ್ರಧಾನ ಅರ್ಚಕರು',
                      'Verified Pradhana Archakas serving Dakshina Kannada'),
              style: TextStyle(
                fontSize: 12,
                color: Theme.of(context).textTheme.bodySmall?.color,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              decoration: InputDecoration(
                hintText: lang.t('ಪುರೋಹಿತರ ಹೆಸರು, ವೇದ ಅಥವಾ ಭಾಷೆ ಹುಡುಕಿ...',
                    'Search Pandiths by name, tradition, or language...'),
                prefixIcon: const Icon(Icons.search),
              ),
              onChanged: bookingProv.setPanditQuery,
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color:
                    isDark ? const Color(0xFF292524) : const Color(0xFFE5E7EB),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _showParikarmis = false),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !_showParikarmis
                              ? Theme.of(context).colorScheme.surface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(
                            '${lang.t('ಪ್ರಧಾನ ಅರ್ಚಕರು', 'Pradhana Archakaru')} (${bookingProv.pradhanaArchakas.length})',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: !_showParikarmis
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: InkWell(
                      onTap: () => setState(() => _showParikarmis = true),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _showParikarmis
                              ? Theme.of(context).colorScheme.surface
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Text(
                            '${lang.t('ಪರಿಕರ್ಮಿಗಳು', 'Parikarmigalu')} (${bookingProv.parikarmis.length})',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _showParikarmis
                                  ? Theme.of(context).colorScheme.onSurface
                                  : Theme.of(context)
                                      .textTheme
                                      .bodySmall
                                      ?.color,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    lang.t('ದಿನಾಂಕದ ಲಭ್ಯತೆ:', 'Date Availability:'),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13),
                  ),
                  InkWell(
                    onTap: _pickFilterDate,
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF292524)
                            : const Color(0xFFF3F4F6),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                      child: Row(
                        children: [
                          Text(
                            DateFormat('dd/MM/yyyy').format(_filterDate),
                            style: const TextStyle(
                                fontWeight: FontWeight.w700, fontSize: 12),
                          ),
                          const SizedBox(width: 6),
                          const Icon(Icons.calendar_today_outlined, size: 14),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 36),
                child: Center(
                  child: Text(
                    lang.t(
                      'ಆಯ್ದ ದಿನಾಂಕ ಅಥವಾ ಹುಡುಕಾಟಕ್ಕೆ ಲಭ್ಯವಿರುವ ಪುರೋಹಿತರು ಕಂಡುಬಂದಿಲ್ಲ.',
                      'No available Pandiths match your search for this date.',
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...list.map(
                (pandit) => PanditCard(
                  pandit: pandit,
                  onTap: () => _selectPoojaForPandit(context, pandit),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
