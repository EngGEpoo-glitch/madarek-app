/// Suggests login emails for a teacher from their display name.
///
/// The name may be Arabic or English (or a mix). Arabic names are converted
/// to Latin letters: common first names use their usual Egyptian spelling
/// (محمد → mohamed, أحمد → ahmed), anything else is transliterated letter by
/// letter (شعبان → shaban).
///
/// Returns up to five suggestions, cleanest first:
///
/// 1. `first.last@domain`
/// 2. `first.middle.last@domain` (only for names of three or more words)
/// 3. `firstlast@domain`
/// 4. `f.last@domain` (first initial)
/// 5. `first.l@domain` (last initial)
/// 6. `last.first@domain`
///
/// A suggestion that already appears in [takenEmails] (compared
/// case-insensitively) gets a number appended instead — `mohamed.ahmed1@…`,
/// then `mohamed.ahmed2@…` — so no returned email is ever in [takenEmails]
/// and the first entry is always the cleanest one still free. A single-word
/// name yields `name@domain`, `name1@domain`, and so on.
///
/// Returns an empty list when the name contains no usable letters.
List<String> suggestTeacherEmails(
  String name, {
  Set<String> takenEmails = const {},
  String domain = 'madarek.com',
}) {
  final tokens = _nameTokens(name);
  if (tokens.isEmpty) return const [];

  final cleanDomain = _cleanDomain(domain);
  final taken = takenEmails.map((e) => e.trim().toLowerCase()).toSet();
  final bases = _localPartBases(tokens);

  final results = <String>[];
  final emitted = <String>{};

  void emit(String base) {
    var candidate = base;
    var suffix = 1;
    while (taken.contains('$candidate@$cleanDomain') ||
        emitted.contains(candidate)) {
      candidate = '$base${suffix++}';
    }
    emitted.add(candidate);
    results.add('$candidate@$cleanDomain');
  }

  for (final base in bases) {
    if (results.length >= _maxSuggestions) break;
    emit(base);
  }
  // Single-word names (or names whose patterns collapse into duplicates)
  // are topped up with numbered variants of the cleanest pattern.
  var suffix = 1;
  while (results.length < _maxSuggestions) {
    final candidate = '${bases.first}${suffix++}';
    if (taken.contains('$candidate@$cleanDomain') ||
        emitted.contains(candidate)) {
      continue;
    }
    emitted.add(candidate);
    results.add('$candidate@$cleanDomain');
  }
  return results;
}

const _maxSuggestions = 5;

/// Local-part patterns for [tokens], cleanest first, duplicates removed.
List<String> _localPartBases(List<String> tokens) {
  final first = tokens.first;
  if (tokens.length == 1) return [first];

  final last = tokens.last;
  final bases = <String>[
    '$first.$last',
    if (tokens.length > 2) tokens.join('.'),
    '$first$last',
    '${first[0]}.$last',
    '$first.${last[0]}',
    '$last.$first',
  ];
  return bases.toSet().toList();
}

/// Splits [name] into Latin-letter tokens, dropping anything unusable.
List<String> _nameTokens(String name) {
  final tokens = <String>[];
  for (final raw in name.split(RegExp(r'[\s\-_]+'))) {
    final token = _latinToken(raw);
    if (token != null) tokens.add(token);
  }
  return tokens;
}

/// Converts one name word to lowercase Latin letters, or null when the word
/// has no letters at all (pure numbers, punctuation, …).
String? _latinToken(String raw) {
  final normalized = _normalizeArabic(raw.trim().toLowerCase());
  if (normalized.isEmpty) return null;

  final known = _commonNames[normalized];
  if (known != null) return known;

  final buffer = StringBuffer();
  for (final rune in normalized.runes) {
    final char = String.fromCharCode(rune);
    final arabic = _arabicLetters[char];
    if (arabic != null) {
      buffer.write(arabic);
    } else if (_isLatinLetterOrDigit(rune)) {
      buffer.write(char);
    } else {
      final folded = _latinFold[char];
      if (folded != null) buffer.write(folded);
      // Anything else (apostrophes, punctuation, …) is dropped.
    }
  }

  var token = buffer.toString();
  if (!token.contains(RegExp(r'[a-z]'))) return null;
  if (token.length > 20) token = token.substring(0, 20);
  return token;
}

bool _isLatinLetterOrDigit(int rune) =>
    (rune >= 0x61 && rune <= 0x7A) || (rune >= 0x30 && rune <= 0x39);

/// Strips Arabic diacritics/tatweel and folds letter variants so dictionary
/// lookup and transliteration see one canonical spelling:
/// أ إ آ → ا, ؤ → و, ئ ى → ي, ة → ه.
String _normalizeArabic(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    // Tanween, harakat, shadda, superscript alef, tatweel.
    if ((rune >= 0x064B && rune <= 0x065F) ||
        rune == 0x0670 ||
        rune == 0x0640) {
      continue;
    }
    buffer.write(
      _arabicVariants[String.fromCharCode(rune)] ?? String.fromCharCode(rune),
    );
  }
  return buffer.toString();
}

const _arabicVariants = <String, String>{
  'أ': 'ا',
  'إ': 'ا',
  'آ': 'ا',
  'ٱ': 'ا',
  'ؤ': 'و',
  'ئ': 'ي',
  'ى': 'ي',
  'ة': 'ه',
  'ی': 'ي', // Persian yeh
  'ک': 'ك', // Persian kaf
};

/// Letter-by-letter Arabic → Latin map, Egyptian-flavoured (ج → g, ذ → z).
/// Keys are post-normalization letters.
const _arabicLetters = <String, String>{
  'ا': 'a',
  'ب': 'b',
  'ت': 't',
  'ث': 'th',
  'ج': 'g',
  'ح': 'h',
  'خ': 'kh',
  'د': 'd',
  'ذ': 'z',
  'ر': 'r',
  'ز': 'z',
  'س': 's',
  'ش': 'sh',
  'ص': 's',
  'ض': 'd',
  'ط': 't',
  'ظ': 'z',
  'ع': 'a',
  'غ': 'gh',
  'ف': 'f',
  'ق': 'q',
  'ك': 'k',
  'ل': 'l',
  'م': 'm',
  'ن': 'n',
  'ه': 'h',
  'و': 'w',
  'ي': 'y',
  'ء': '',
  'پ': 'p',
  'چ': 'ch',
  'ڤ': 'v',
  'گ': 'g',
};

/// Accented Latin letters folded to plain ASCII (José → jose).
const _latinFold = <String, String>{
  'à': 'a',
  'á': 'a',
  'â': 'a',
  'ã': 'a',
  'ä': 'a',
  'å': 'a',
  'æ': 'ae',
  'ç': 'c',
  'è': 'e',
  'é': 'e',
  'ê': 'e',
  'ë': 'e',
  'ì': 'i',
  'í': 'i',
  'î': 'i',
  'ï': 'i',
  'ñ': 'n',
  'ò': 'o',
  'ó': 'o',
  'ô': 'o',
  'õ': 'o',
  'ö': 'o',
  'ø': 'o',
  'ù': 'u',
  'ú': 'u',
  'û': 'u',
  'ü': 'u',
  'ý': 'y',
  'ÿ': 'y',
  'ß': 'ss',
  'œ': 'oe',
};

/// Common names with their usual Egyptian Latin spelling. Keys are
/// normalized (أحمد is stored as احمد, فاطمة as فاطمه, مصطفى as مصطفي).
const _commonNames = <String, String>{
  'محمد': 'mohamed',
  'احمد': 'ahmed',
  'علي': 'ali',
  'حسن': 'hassan',
  'ابراهيم': 'ibrahim',
  'يوسف': 'yousef',
  'خالد': 'khaled',
  'عمر': 'omar',
  'فاطمه': 'fatma',
  'مريم': 'mariam',
  'ساره': 'sara',
  'نور': 'nour',
  'محمود': 'mahmoud',
  'مصطفي': 'mostafa',
  'عبدالله': 'abdullah',
  'عبدالرحمن': 'abdulrahman',
  'عبد': 'abd',
  'ابو': 'abu',
  'بن': 'bin',
  'ابن': 'ibn',
  'حسين': 'hussein',
  'كريم': 'karim',
  'طارق': 'tarek',
  'سامي': 'samy',
  'هاني': 'hany',
  'وليد': 'walid',
  'عمرو': 'amr',
  'شريف': 'sherif',
  'عادل': 'adel',
  'سعيد': 'said',
  'رمضان': 'ramadan',
  'جمال': 'gamal',
  'جلال': 'galal',
  'مجدي': 'magdy',
  'ناصر': 'nasser',
  'هشام': 'hesham',
  'ايمن': 'ayman',
  'اشرف': 'ashraf',
  'اسامه': 'osama',
  'اسلام': 'islam',
  'ايمان': 'eman',
  'اسماء': 'asmaa',
  'الاء': 'alaa',
  'دعاء': 'doaa',
  'وفاء': 'wafaa',
  'هناء': 'hanaa',
  'شيماء': 'shaimaa',
  'ايه': 'aya',
  'ريهام': 'reham',
  'نهي': 'noha',
  'سلمي': 'salma',
  'ياسمين': 'yasmin',
  'هبه': 'heba',
  'ناديه': 'nadia',
  'مني': 'mona',
  'هدي': 'hoda',
  'رنا': 'rana',
  'دينا': 'dina',
  'ليلي': 'layla',
  'خديجه': 'khadija',
  'اميره': 'amira',
  'سامح': 'sameh',
  'ماجد': 'maged',
  'رامي': 'ramy',
  'نبيل': 'nabil',
  'عزيز': 'aziz',
  'فواد': 'fouad',
  'زياد': 'ziad',
  'بلال': 'bilal',
  'حمزه': 'hamza',
  'طه': 'taha',
  'يحيي': 'yehia',
  'زكريا': 'zakaria',
  'عيسي': 'issa',
  'موسي': 'moussa',
  'سليمان': 'soliman',
  'عثمان': 'osman',
  'رضوان': 'radwan',
  'فهمي': 'fahmy',
  'حسني': 'hosny',
  'رشدي': 'roshdy',
  'فتحي': 'fathy',
  'صبحي': 'sobhy',
  'حمدي': 'hamdy',
  'سمير': 'samir',
  'حاتم': 'hatem',
  'كمال': 'kamal',
  'جابر': 'gaber',
  'صابر': 'saber',
  'نادر': 'nader',
  'عاشور': 'ashour',
  'منصور': 'mansour',
  'محفوظ': 'mahfouz',
  'معتز': 'moataz',
  'رضا': 'reda',
  'علاء': 'alaa',
  'بهاء': 'bahaa',
  'ضياء': 'diaa',
  'سناء': 'sanaa',
  'رجاء': 'ragaa',
  'صفاء': 'safaa',
  'نجلاء': 'naglaa',
  'سلام': 'salam',
  'سحر': 'sahar',
  'امل': 'amal',
  'عبير': 'abeer',
  'غاده': 'ghada',
  'رانيا': 'rania',
  'شيرين': 'sherin',
  'نسرين': 'nesrin',
  'مروه': 'marwa',
  'داليا': 'dalia',
  'هاله': 'hala',
  'نشوي': 'nashwa',
  'سمر': 'samar',
  'ريم': 'reem',
  'لينا': 'lina',
  'جنا': 'jana',
  'ملك': 'malak',
  'حبيبه': 'habiba',
  'فرح': 'farah',
  'ياسين': 'yassin',
  'ادم': 'adam',
  'انس': 'anas',
  'سيف': 'seif',
  'كيان': 'kayan',
  'ليان': 'layan',
  'تاليا': 'talia',
};

String _cleanDomain(String domain) {
  var cleaned = domain.trim().toLowerCase();
  while (cleaned.startsWith('@')) {
    cleaned = cleaned.substring(1);
  }
  if (cleaned.isEmpty ||
      cleaned.contains('@') ||
      cleaned.contains(RegExp(r'\s'))) {
    return 'madarek.com';
  }
  return cleaned;
}
