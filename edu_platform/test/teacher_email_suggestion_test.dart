import 'package:flutter_test/flutter_test.dart';

import 'package:madarek/features/admin/domain/teacher_email_suggestion.dart';

void main() {
  group('suggestTeacherEmails', () {
    test('Arabic name: cleanest suggestion is first.last@madarek.com', () {
      final suggestions = suggestTeacherEmails('محمد أحمد');

      expect(suggestions.first, 'mohamed.ahmed@madarek.com');
      expect(suggestions, hasLength(5));
      expect(suggestions, contains('mohamedahmed@madarek.com'));
      expect(suggestions, contains('m.ahmed@madarek.com'));
      expect(suggestions, contains('mohamed.a@madarek.com'));
      expect(suggestions, contains('ahmed.mohamed@madarek.com'));
    });

    test('common Arabic names use their usual spelling', () {
      const expected = <String, String>{
        'محمد': 'mohamed',
        'أحمد': 'ahmed',
        'علي': 'ali',
        'حسن': 'hassan',
        'إبراهيم': 'ibrahim',
        'يوسف': 'yousef',
        'خالد': 'khaled',
        'عمر': 'omar',
        'فاطمة': 'fatma',
        'مريم': 'mariam',
        'سارة': 'sara',
        'نور': 'nour',
        'محمود': 'mahmoud',
        'مصطفى': 'mostafa',
        'عبدالله': 'abdullah',
      };
      for (final entry in expected.entries) {
        expect(
          suggestTeacherEmails(entry.key).first,
          '${entry.value}@madarek.com',
          reason: entry.key,
        );
      }
    });

    test('unknown Arabic names are transliterated letter by letter', () {
      expect(
        suggestTeacherEmails('سلام شعبان').first,
        'salam.shaban@madarek.com',
      );
    });

    test('diacritics, tatweel and ة/ى spelling variants are normalized', () {
      expect(suggestTeacherEmails('مُحَمَّد').first, 'mohamed@madarek.com');
      expect(suggestTeacherEmails('محمــد').first, 'mohamed@madarek.com');
      expect(suggestTeacherEmails('فاطمه').first, 'fatma@madarek.com');
      expect(suggestTeacherEmails('مصطفي').first, 'mostafa@madarek.com');
    });

    test('English names are lowercased and cleaned', () {
      expect(
        suggestTeacherEmails('John Smith').first,
        'john.smith@madarek.com',
      );
      expect(
        suggestTeacherEmails('  JOHN   SMITH ').first,
        'john.smith@madarek.com',
      );
      expect(
        suggestTeacherEmails("Mary-Jane O'Brien").first,
        'mary.obrien@madarek.com',
      );
      expect(
        suggestTeacherEmails('José García').first,
        'jose.garcia@madarek.com',
      );
    });

    test('mixed Arabic and English names work', () {
      expect(
        suggestTeacherEmails('Mohamed أحمد').first,
        'mohamed.ahmed@madarek.com',
      );
    });

    test('three-word names use first and last, plus the full dotted form', () {
      final suggestions = suggestTeacherEmails('محمد أحمد علي');

      expect(suggestions.first, 'mohamed.ali@madarek.com');
      expect(suggestions, contains('mohamed.ahmed.ali@madarek.com'));
      expect(suggestions, hasLength(5));
    });

    test('single-word name is topped up with numbered variants', () {
      expect(suggestTeacherEmails('محمد'), <String>[
        'mohamed@madarek.com',
        'mohamed1@madarek.com',
        'mohamed2@madarek.com',
        'mohamed3@madarek.com',
        'mohamed4@madarek.com',
      ]);
    });

    test('taken emails are avoided by appending numbers', () {
      final suggestions = suggestTeacherEmails(
        'محمد أحمد',
        takenEmails: {'mohamed.ahmed@madarek.com'},
      );

      expect(suggestions.first, 'mohamed.ahmed1@madarek.com');
      expect(suggestions, isNot(contains('mohamed.ahmed@madarek.com')));
    });

    test('numbering skips taken numbered variants too', () {
      final suggestions = suggestTeacherEmails(
        'محمد أحمد',
        takenEmails: {
          'mohamed.ahmed@madarek.com',
          'mohamed.ahmed1@madarek.com',
          'mohamed.ahmed2@madarek.com',
        },
      );

      expect(suggestions.first, 'mohamed.ahmed3@madarek.com');
    });

    test('taken comparison is case-insensitive', () {
      final suggestions = suggestTeacherEmails(
        'محمد أحمد',
        takenEmails: {'Mohamed.Ahmed@Madarek.com'},
      );

      expect(suggestions.first, 'mohamed.ahmed1@madarek.com');
    });

    test('no suggestion is ever taken, duplicated, or malformed', () {
      const taken = {
        'mohamed.ahmed@madarek.com',
        'mohamedahmed@madarek.com',
        'm.ahmed@madarek.com',
      };
      final suggestions = suggestTeacherEmails('محمد أحمد', takenEmails: taken);

      expect(suggestions.toSet(), hasLength(suggestions.length));
      for (final suggestion in suggestions) {
        expect(taken, isNot(contains(suggestion)));
        expect(suggestion, matches(RegExp(r'^[a-z0-9.]+@madarek\.com$')));
      }
    });

    test('custom domain is used and cleaned', () {
      expect(
        suggestTeacherEmails('محمد أحمد', domain: 'school.edu.eg').first,
        'mohamed.ahmed@school.edu.eg',
      );
      expect(
        suggestTeacherEmails('محمد أحمد', domain: '@School.Edu.Eg').first,
        'mohamed.ahmed@school.edu.eg',
      );
      expect(
        suggestTeacherEmails('محمد أحمد', domain: '  ').first,
        'mohamed.ahmed@madarek.com',
      );
    });

    test('unusable names return an empty list', () {
      expect(suggestTeacherEmails(''), isEmpty);
      expect(suggestTeacherEmails('   '), isEmpty);
      expect(suggestTeacherEmails('123 456'), isEmpty);
      expect(suggestTeacherEmails('!!! ---'), isEmpty);
    });

    test('same input always gives the same suggestions', () {
      expect(
        suggestTeacherEmails('يوسف محمد شعبان'),
        suggestTeacherEmails('يوسف محمد شعبان'),
      );
      expect(
        suggestTeacherEmails('يوسف محمد شعبان').first,
        'yousef.shaban@madarek.com',
      );
    });
  });
}
