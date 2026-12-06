import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/core/error/failures.dart';
import 'package:madarek/core/services/gemini_service.dart';

void main() {
  test('a build without the key tells the student nothing technical', () {
    final service = GeminiService(apiKey: '');

    expect(
      () => service.startChat(systemPrompt: 'أنت مساعد.'),
      throwsA(
        isA<AppFailure>().having(
          (failure) => failure.message,
          'message',
          'المساعد غير متاح حاليًا. جرّب مرة أخرى بعد قليل.',
        ),
      ),
    );
  });

  test('the missing-key message never names the environment variable', () {
    final service = GeminiService(apiKey: '');

    try {
      service.startChat(systemPrompt: 'أنت مساعد.');
      fail('startChat should have thrown');
    } on AppFailure catch (failure) {
      expect(failure.message, isNot(contains('GEMINI')));
      expect(failure.message, isNot(contains('مفتاح')));
    }
  });
}
