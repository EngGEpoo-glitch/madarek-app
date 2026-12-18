import 'package:madarek/features/student/domain/registration_validation.dart';
import 'package:madarek/shared/utils/phone_country.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final egypt = phoneCountryByIso('EG');

  group('parent phone country validation', () {
    test('Egyptian eleven-digit mobile is accepted and stored with +20', () {
      expect(parentPhoneError('01012345678', egypt), isNull);
      expect(internationalParentPhone('01012345678', egypt), '+201012345678');
    });

    test('Egyptian ten digits is refused', () {
      expect(parentPhoneError('0101234567', egypt), isNotNull);
      expect(internationalParentPhone('0101234567', egypt), isNull);
    });

    test('Egyptian number with a landline-style prefix is refused', () {
      expect(parentPhoneError('01312345678', egypt), isNotNull);
    });

    test('international and Arabic-Indic forms normalize to the same', () {
      expect(
        internationalParentPhone('+20 101 234 5678', egypt),
        '+201012345678',
      );
      expect(internationalParentPhone('٠١٠١٢٣٤٥٦٧٨', egypt), '+201012345678');
    });

    test('Saudi number needs its own length', () {
      final saudi = phoneCountryByIso('SA');
      expect(parentPhoneError('0512345678', saudi), isNull);
      expect(parentPhoneError('051234567', saudi), isNotNull);
      expect(internationalParentPhone('0512345678', saudi), '+966512345678');
    });
  });

  group('registration validation', () {
    String? errorFor(String phone) => registrationInputError(
      code: 'ABCD2345',
      name: 'طالب',
      parentPhone: phone,
      recoveryEmail: 'student@example.com',
      grade: 3,
      allowedGrades: const [3],
    );

    test('ten-digit Egyptian parent phone blocks registration', () {
      expect(errorFor('0101234567'), contains('11'));
    });

    test('eleven-digit Egyptian parent phone passes', () {
      expect(errorFor('01012345678'), isNull);
    });
  });
}
