import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/services/gemini_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/language_provider.dart';
import '../../widgets/sudharshana_logo.dart';

class AiAssistantScreen extends StatefulWidget {
  const AiAssistantScreen({super.key});

  @override
  State<AiAssistantScreen> createState() => _AiAssistantScreenState();
}

class _AiAssistantScreenState extends State<AiAssistantScreen> {
  final TextEditingController _msgCtrl = TextEditingController();
  String _activeModelId = 'gemini-hydrogen-v2';

  final List<Map<String, String>> _messages = [
    {
      'role': 'assistant',
      'text': 'Namaskara! 🙏 I am your Anantham Gemini Hydrogen AI Vedic Assistant. Ask me anything about poojas, Sanskrit mantras, rituals, auspicious dates, or samagri requirements.',
    }
  ];
  bool _loading = false;

  Future<void> _send() async {
    final text = _msgCtrl.text.trim();
    if (text.isEmpty) return;
    _msgCtrl.clear();

    setState(() {
      _messages.add({'role': 'user', 'text': text});
      _loading = true;
    });

    final reply = await GeminiService.askGeminiPoojaAssistant(
      text,
      modelId: _activeModelId,
    );

    if (!mounted) return;
    setState(() {
      _messages.add({'role': 'assistant', 'text': reply});
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();

    return Scaffold(
      appBar: AppBar(
        flexibleSpace: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.headerDarkStart, AppTheme.headerDarkAmber],
            ),
          ),
        ),
        title: Row(
          children: [
            const SudharshanaLogo(size: 26, color: Color(0xFFFBBF24)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                lang.t('ಜೆಮಿನಿ ಹೈಡ್ರೋಜನ್ ಪೂಜಾ ಸಹಾಯಕ', 'Gemini Hydrogen AI Assistant'),
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.symmetric(vertical: 10),
            child: LanguageToggleButton(),
          ),
        ],
      ),
      body: Column(
        children: [
          // Model Selection Bar
          Container(
            color: const Color(0xFFFFFBEB),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                const Icon(Icons.auto_awesome, color: Color(0xFFB45309), size: 18),
                const SizedBox(width: 8),
                Text(
                  lang.t('ಎಐ ಮಾದರಿ:', 'AI Model:'),
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: Color(0xFF78350F)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: GeminiService.availableModels.map((m) {
                        final selected = m['id'] == _activeModelId;
                        return Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(m['name'] ?? '', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700)),
                            selected: selected,
                            selectedColor: const Color(0xFFFDE68A),
                            onSelected: (_) => setState(() => _activeModelId = m['id']!),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFFCD34D)),

          // Messages View
          Expanded(
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: _messages.length,
              itemBuilder: (context, i) {
                final m = _messages[i];
                final isUser = m['role'] == 'user';
                return Align(
                  alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(14),
                    constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.82),
                    decoration: BoxDecoration(
                      color: isUser ? const Color(0xFF991B1B) : AppTheme.sandalwoodCream,
                      borderRadius: BorderRadius.circular(14),
                      border: isUser ? null : Border.all(color: const Color(0xFFFCD34D)),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withOpacity(0.04),
                          blurRadius: 4,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (!isUser)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Row(
                              children: [
                                const Icon(Icons.stars, size: 12, color: Color(0xFFB45309)),
                                const SizedBox(width: 4),
                                Text(
                                  _activeModelId == 'gemini-hydrogen-v2' ? 'Gemini Hydrogen AI' : _activeModelId,
                                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                                ),
                              ],
                            ),
                          ),
                        Text(
                          m['text'] ?? '',
                          style: TextStyle(
                            color: isUser ? Colors.white : const Color(0xFF1C1917),
                            fontSize: 14,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: LinearProgressIndicator(color: Color(0xFFD97706)),
            ),

          // Message Input Field
          Container(
            padding: const EdgeInsets.all(12),
            color: Colors.white,
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _msgCtrl,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    decoration: InputDecoration(
                      hintText: lang.t('ಪೂಜೆ, ಮಂತ್ರ ಅಥವಾ ಮುಹೂರ್ತದ ಬಗ್ಗೆ ಕೇಳಿ...', 'Ask about poojas, mantras, muhurthas...'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _loading ? null : _send,
                  icon: const Icon(Icons.send),
                  style: IconButton.styleFrom(backgroundColor: const Color(0xFFB45309)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
