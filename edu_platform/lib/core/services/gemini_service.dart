import 'package:google_generative_ai/google_generative_ai.dart';

import '../error/failures.dart';

class GeminiService {
  GeminiService({String? apiKey}) : _apiKey = apiKey ?? _configuredApiKey;

  static const _configuredApiKey = String.fromEnvironment('GEMINI_API_KEY');

  final String _apiKey;
  ChatSession? _chat;

  void startChat({required String systemPrompt}) {
    if (_apiKey.isEmpty) {
      throw const AppFailure(
        'مفتاح Gemini غير مضبوط. أضفه عبر GEMINI_API_KEY.',
      );
    }

    final model = GenerativeModel(
      model: 'gemini-1.5-flash',
      apiKey: _apiKey,
      systemInstruction: Content.system(systemPrompt),
    );
    _chat = model.startChat();
  }

  Future<String> sendMessage(String message) async {
    final chat = _chat;
    if (chat == null) {
      throw const AppFailure('تعذر بدء المحادثة. أعد فتح الصفحة.');
    }

    try {
      final response = await chat.sendMessage(Content.text(message));
      final text = response.text?.trim();
      if (text == null || text.isEmpty) {
        throw const AppFailure('لم يصل رد من المساعد. حاول مرة أخرى.');
      }
      return text;
    } on AppFailure {
      rethrow;
    } catch (_) {
      throw const AppFailure(
        'تعذر الاتصال بالمساعد الآن. تحقق من الإنترنت وحاول مجددًا.',
      );
    }
  }
}
