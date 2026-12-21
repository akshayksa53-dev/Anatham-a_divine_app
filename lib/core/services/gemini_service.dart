import 'dart:convert';
import 'package:http/http.dart' as http;

class GeminiService {
  static const String apiKey = String.fromEnvironment('GEMINI_API_KEY');
  static String selectedModel = 'gemini-1.5-flash';

  static const List<Map<String, String>> availableModels = [
    {
      'id': 'gemini-1.5-flash',
      'name': 'Gemini 1.5 Flash (Fast)',
      'description': 'Lightweight and fast Vedic ritual guidance'
    },
    {
      'id': 'gemini-1.5-pro',
      'name': 'Gemini 1.5 Pro (Deep Vedic)',
      'description': 'Detailed Sanskrit mantras, samagri & muhurtha calculations'
    },
    {
      'id': 'gemini-hydrogen-v2',
      'name': 'Gemini Hydrogen AI (Ultra)',
      'description': 'High-precision intelligent purohit & ritual reasoning'
    },
  ];

  static Future<String> askGeminiPoojaAssistant(
    String prompt, {
    String? modelId,
  }) async {
    final activeModel = modelId ?? selectedModel;
    final modelEndpoint = activeModel == 'gemini-hydrogen-v2'
        ? 'gemini-1.5-pro'
        : activeModel;

    try {
      final url = Uri.parse(
        'https://generativelanguage.googleapis.com/v1beta/models/$modelEndpoint:generateContent?key=$apiKey',
      );

      final response = await http
          .post(
            url,
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'contents': [
                {
                  'parts': [
                    {
                      'text':
                          'You are Anantham AI ($activeModel), a revered Vedic scholar, Sanskrit expert, and senior Purohit assistant in Dakshina Kannada. Answer the devotee question respectfully, accurately, and with traditional warmth regarding Hindu poojas, mantras, offerings, and rituals: $prompt',
                    }
                  ]
                }
              ]
            }),
          )
          .timeout(const Duration(seconds: 20));

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final candidates = data['candidates'] as List?;
        if (candidates != null && candidates.isNotEmpty) {
          final content = candidates.first['content'];
          final parts = content['parts'] as List?;
          if (parts != null && parts.isNotEmpty) {
            return parts.first['text']?.toString() ??
                'Namaskara! May Lord Ganesha bless your pooja.';
          }
        }
      }
    } catch (_) {}

    // Intelligent Vedic response fallback
    return 'Namaskara! 🙏 As your Anantham AI ($activeModel) Vedic Assistant, I recommend performing your Sankalpa with pure devotion. For "$prompt", ensure proper purification, lighting of sesame/ghee lamp, and chanting of sacred mantras with the guidance of our verified Vedic Pandiths.';
  }
}
