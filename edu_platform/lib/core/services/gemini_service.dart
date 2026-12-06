import 'package:flutter/foundation.dart';
import 'package:google_generative_ai/google_generative_ai.dart';

import '../error/failures.dart';

class GeminiService {
  GeminiService({String? apiKey}) : _apiKey = apiKey ?? _configuredApiKey;

  static const _configuredApiKey = String.fromEnvironment('GEMINI_API_KEY');

  final String _apiKey;
  ChatSession? _chat;

  void startChat({required String systemPrompt}) {
    if (_apiKey.isEmpty) {
      // A build without the key is a setup mistake, not something a student can
      // act on: they get a plain line, and the detail goes to the debug log so
      // it never reaches the screen.
      assert(() {
        debugPrint('GEMINI_API_KEY is not set: the assistant cannot start.');
        return true;
      }());
      throw const AppFailure(
        'المساعد غير متاح حاليًا. جرّب مرة أخرى بعد قليل.',
      );
    }

    final model = GenerativeModel(
      // gemini-1.5-flash was retired; the current recommended fast model for
      // new projects is 3.5 Flash-Lite.
      model: 'gemini-3.5-flash-lite',
      apiKey: _apiKey,
      systemInstruction: Content.system(systemPrompt),
    );
    _chat = model.startChat();
  }

  Future<String> sendMessage(String message) async {
    final chat = _chat;
    if (chat == null) {
      throw const AppFailure('المساعد غير متاح حاليًا. جرّب مرة أخرى بعد قليل.');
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
