/// Countries a parent phone can belong to, with the exact national-number
/// length each one uses.
///
/// Yousef's rule: the number has to be realistic. An Egyptian parent number
/// is eleven digits (01xxxxxxxxx); ten digits is refused. The student picks
/// the country first, the length is checked against that country, and the
/// stored value carries the dial code (`+201012345678`) so WhatsApp links and
/// the security rules never have to guess which country a bare number is from.
library;

class PhoneCountry {
  const PhoneCountry({
    required this.iso,
    required this.nameAr,
    required this.dialCode,
    required this.nationalLength,
    this.nationalPattern,
    this.example,
  });

  /// ISO 3166-1 alpha-2, stored next to the number as `parentPhoneCountry`.
  final String iso;

  final String nameAr;

  /// Without the plus: Egypt is `20`.
  final String dialCode;

  /// Digits in the national form as people write it locally, including the
  /// leading zero where the country uses one (Egypt: 11).
  final int nationalLength;

  /// Extra shape check on the national digits, when the country has one
  /// (Egyptian mobiles start 010/011/012/015).
  final RegExp? nationalPattern;

  final String? example;

  String get label => '$nameAr (+$dialCode)';
}

final List<PhoneCountry> phoneCountries = [
  PhoneCountry(
    iso: 'EG',
    nameAr: 'مصر',
    dialCode: '20',
    nationalLength: 11,
    nationalPattern: RegExp(r'^01[0125][0-9]{8}$'),
    example: '01012345678',
  ),
  PhoneCountry(
    iso: 'SA',
    nameAr: 'السعودية',
    dialCode: '966',
    nationalLength: 10,
    nationalPattern: RegExp(r'^05[0-9]{8}$'),
    example: '0512345678',
  ),
  PhoneCountry(
    iso: 'AE',
    nameAr: 'الإمارات',
    dialCode: '971',
    nationalLength: 10,
    nationalPattern: RegExp(r'^05[0-9]{8}$'),
    example: '0501234567',
  ),
  PhoneCountry(
    iso: 'KW',
    nameAr: 'الكويت',
    dialCode: '965',
    nationalLength: 8,
    nationalPattern: RegExp(r'^[569][0-9]{7}$'),
    example: '51234567',
  ),
  PhoneCountry(
    iso: 'QA',
    nameAr: 'قطر',
    dialCode: '974',
    nationalLength: 8,
    nationalPattern: RegExp(r'^[3567][0-9]{7}$'),
    example: '33123456',
  ),
  PhoneCountry(
    iso: 'JO',
    nameAr: 'الأردن',
    dialCode: '962',
    nationalLength: 10,
    nationalPattern: RegExp(r'^07[789][0-9]{7}$'),
    example: '0791234567',
  ),
  PhoneCountry(
    iso: 'PS',
    nameAr: 'فلسطين',
    dialCode: '970',
    nationalLength: 10,
    nationalPattern: RegExp(r'^05[69][0-9]{7}$'),
    example: '0591234567',
  ),
  PhoneCountry(
    iso: 'LB',
    nameAr: 'لبنان',
    dialCode: '961',
    nationalLength: 8,
    nationalPattern: RegExp(r'^0?[37][0-9]{6,7}$'),
    example: '03123456',
  ),
  PhoneCountry(
    iso: 'IQ',
    nameAr: 'العراق',
    dialCode: '964',
    nationalLength: 11,
    nationalPattern: RegExp(r'^07[3-9][0-9]{8}$'),
    example: '07701234567',
  ),
  PhoneCountry(
    iso: 'SY',
    nameAr: 'سوريا',
    dialCode: '963',
    nationalLength: 10,
    nationalPattern: RegExp(r'^09[0-9]{8}$'),
    example: '0912345678',
  ),
  PhoneCountry(
    iso: 'YE',
    nameAr: 'اليمن',
    dialCode: '967',
    nationalLength: 9,
    nationalPattern: RegExp(r'^7[0-9]{8}$'),
    example: '712345678',
  ),
  PhoneCountry(
    iso: 'LY',
    nameAr: 'ليبيا',
    dialCode: '218',
    nationalLength: 10,
    nationalPattern: RegExp(r'^09[1-5][0-9]{7}$'),
    example: '0911234567',
  ),
  PhoneCountry(
    iso: 'DZ',
    nameAr: 'الجزائر',
    dialCode: '213',
    nationalLength: 10,
    nationalPattern: RegExp(r'^0[567][0-9]{8}$'),
    example: '0551234567',
  ),
  PhoneCountry(
    iso: 'MA',
    nameAr: 'المغرب',
    dialCode: '212',
    nationalLength: 10,
    nationalPattern: RegExp(r'^0[67][0-9]{8}$'),
    example: '0612345678',
  ),
  PhoneCountry(
    iso: 'TN',
    nameAr: 'تونس',
    dialCode: '216',
    nationalLength: 8,
    nationalPattern: RegExp(r'^[24579][0-9]{7}$'),
    example: '20123456',
  ),
  PhoneCountry(
    iso: 'SD',
    nameAr: 'السودان',
    dialCode: '249',
    nationalLength: 10,
    nationalPattern: RegExp(r'^09[0-9]{8}$'),
    example: '0911234567',
  ),
  PhoneCountry(
    iso: 'OM',
    nameAr: 'عُمان',
    dialCode: '968',
    nationalLength: 8,
    nationalPattern: RegExp(r'^[79][0-9]{7}$'),
    example: '91234567',
  ),
  PhoneCountry(
    iso: 'BH',
    nameAr: 'البحرين',
    dialCode: '973',
    nationalLength: 8,
    nationalPattern: RegExp(r'^[36][0-9]{7}$'),
    example: '33123456',
  ),
];

PhoneCountry phoneCountryByIso(String? iso) {
  for (final country in phoneCountries) {
    if (country.iso == iso) return country;
  }
  return phoneCountries.first;
}

/// Digits only, with Arabic-Indic digits folded to Latin and a leading
/// international prefix for [country] stripped back to the national form, so
/// `+20 101 234 5678`, `00201012345678` and `01012345678` are one number.
String nationalPhoneDigits(String raw, PhoneCountry country) {
  var digits = raw.replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
    final code = match.group(0)!.codeUnitAt(0);
    final zero = code >= 0x06F0 ? 0x06F0 : 0x0660;
    return '${code - zero}';
  });
  digits = digits.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.startsWith('00${country.dialCode}')) {
    digits = digits.substring(2 + country.dialCode.length);
  } else if (digits.startsWith(country.dialCode) &&
      digits.length == country.dialCode.length + country.nationalLength - 1) {
    // International form: dial code + national number without its zero.
    digits = digits.substring(country.dialCode.length);
  }
  // Restore the trunk zero the international form drops, for the countries
  // whose national form carries one.
  if (digits.length == country.nationalLength - 1 &&
      !digits.startsWith('0') &&
      (country.example?.startsWith('0') ?? false)) {
    digits = '0$digits';
  }
  return digits;
}

/// The Arabic message for a bad parent number, or null when [raw] is a real
/// [country] number of exactly the right length.
String? parentPhoneError(String raw, PhoneCountry country) {
  final digits = nationalPhoneDigits(raw, country);
  if (digits.isEmpty) return 'اكتب رقم هاتف ولي الأمر.';
  if (digits.length != country.nationalLength) {
    return 'رقم ولي الأمر في ${country.nameAr} لازم يكون '
        '${country.nationalLength} رقم بالظبط'
        '${country.example == null ? '' : '، زي ${country.example}'}. '
        'اللي كتبته ${digits.length} رقم.';
  }
  final pattern = country.nationalPattern;
  if (pattern != null && !pattern.hasMatch(digits)) {
    return 'رقم ولي الأمر مش شكله رقم موبايل صحيح في ${country.nameAr}'
        '${country.example == null ? '' : '، اكتبه زي ${country.example}'}.';
  }
  return null;
}

/// The stored form: `+` + dial code + national number without its trunk zero.
/// Null when the number is not valid for [country].
String? internationalParentPhone(String raw, PhoneCountry country) {
  if (parentPhoneError(raw, country) != null) return null;
  var digits = nationalPhoneDigits(raw, country);
  if (digits.startsWith('0')) digits = digits.substring(1);
  return '+${country.dialCode}$digits';
}
