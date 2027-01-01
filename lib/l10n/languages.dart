import 'dart:ui';

/// (code, native name, English name). The position is the saved language index,
/// so only ever append. 0–10 are built into the Dart string lists; the rest
/// load from assets/l10n/<code>.json.
const kLanguages = <(String, String, String)>[
  ('en', 'English', 'English'),
  ('ja', '日本語', 'Japanese'),
  ('de', 'Deutsch', 'German'),
  ('ko', '한국어', 'Korean'),
  ('fr', 'Français', 'French'),
  ('zh', '中文', 'Chinese'),
  ('es', 'Español', 'Spanish'),
  ('pt', 'Português', 'Portuguese'),
  ('it', 'Italiano', 'Italian'),
  ('nl', 'Nederlands', 'Dutch'),
  ('ar', 'العربية', 'Arabic'),
  ('bn', 'বাংলা', 'Bengali'),
  ('ca', 'Català', 'Catalan'),
  ('cs', 'Čeština', 'Czech'),
  ('da', 'Dansk', 'Danish'),
  ('el', 'Ελληνικά', 'Greek'),
  ('fi', 'Suomi', 'Finnish'),
  ('gu', 'ગુજરાતી', 'Gujarati'),
  ('he', 'עברית', 'Hebrew'),
  ('hi', 'हिन्दी', 'Hindi'),
  ('hr', 'Hrvatski', 'Croatian'),
  ('hu', 'Magyar', 'Hungarian'),
  ('id', 'Bahasa Indonesia', 'Indonesian'),
  ('kn', 'ಕನ್ನಡ', 'Kannada'),
  ('ml', 'മലയാളം', 'Malayalam'),
  ('mr', 'मराठी', 'Marathi'),
  ('ms', 'Bahasa Melayu', 'Malay'),
  ('no', 'Norsk', 'Norwegian'),
  ('or', 'ଓଡ଼ିଆ', 'Odia'),
  ('pa', 'ਪੰਜਾਬੀ', 'Punjabi'),
  ('pl', 'Polski', 'Polish'),
  ('ro', 'Română', 'Romanian'),
  ('ru', 'Русский', 'Russian'),
  ('sk', 'Slovenčina', 'Slovak'),
  ('sl', 'Slovenščina', 'Slovenian'),
  ('sv', 'Svenska', 'Swedish'),
  ('ta', 'தமிழ்', 'Tamil'),
  ('te', 'తెలుగు', 'Telugu'),
  ('th', 'ไทย', 'Thai'),
  ('tr', 'Türkçe', 'Turkish'),
  ('uk', 'Українська', 'Ukrainian'),
  ('ur', 'اردو', 'Urdu'),
  ('vi', 'Tiếng Việt', 'Vietnamese'),
  ('zh-Hant', '繁體中文', 'Chinese (Traditional)'),
];

const kBuiltInLanguages = 11;

String languageCodeAt(int i) => kLanguages[i >= 0 && i < kLanguages.length ? i : 0].$1;

Locale localeAt(int i) {
  final c = languageCodeAt(i);
  return c == 'zh-Hant'
      ? const Locale.fromSubtags(languageCode: 'zh', scriptCode: 'Hant')
      : Locale(c);
}

/// The name intl's date formatting knows the language by.
String intlLocaleAt(int i) => languageCodeAt(i) == 'zh-Hant' ? 'zh_TW' : languageCodeAt(i);

bool isRtlLanguage(int i) => const ['ar', 'he', 'ur'].contains(languageCodeAt(i));

/// Best match for the device's preferred locales, English if none.
int deviceLanguageIndex(List<Locale> locales) {
  for (final l in locales) {
    var code = const {'iw': 'he', 'in': 'id', 'nb': 'no', 'nn': 'no'}[l.languageCode] ?? l.languageCode;
    if (code == 'zh' && (l.scriptCode == 'Hant' || const ['TW', 'HK', 'MO'].contains(l.countryCode))) {
      code = 'zh-Hant';
    }
    final i = kLanguages.indexWhere((e) => e.$1 == code);
    if (i >= 0) return i;
  }
  return 0;
}
