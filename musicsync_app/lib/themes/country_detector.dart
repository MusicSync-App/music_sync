/// Detecția automată a temei (țării) pentru un playlist sau un post de
/// radio. Funcții pure — fără Flutter — ca să poată fi testate direct.
library;

import 'dart:math';

const String kDefaultThemeId = 'grecia';

/// Cod ISO de țară (ex. al unui post de radio) -> ID temă.
const Map<String, String> kCountryCodeToTheme = {
  'GR': 'grecia',
  'CY': 'grecia',
  'TR': 'turcia',
  'AM': 'armenia',
  'IR': 'iran',
  'AZ': 'azerbaidjan',
  'BA': 'bosnia',
  'RS': 'serbia',
  'RO': 'romania',
  'MD': 'romania',
  'GE': 'georgia',
  'HR': 'bosnia',
  'ME': 'bosnia',
  'MK': 'bosnia',
  'XK': 'bosnia',
  'KZ': 'central asia',
  'UZ': 'central asia',
  'KG': 'central asia',
  'TJ': 'central asia',
  'TM': 'central asia',
};

/// Prioritate: țara adăugată de utilizator > tema comună (comunitate) >
/// maparea inclusă în aplicație.
String themeForCountryCode(String? countryCode) {
  final code = (countryCode ?? '').toUpperCase();
  // O țară adăugată de utilizator are prioritate (ex. "Serbia" separat de Bosnia).
  for (final rule in _customRules.values) {
    if (rule.countryCode == code) return rule.themeId;
  }
  for (final rule in _sharedRules.values) {
    if (rule.countryCode == code) return rule.themeId;
  }
  return kCountryCodeToTheme[code] ?? kDefaultThemeId;
}

// ── Teme adăugate de utilizator ("Adaugă țară") ─────────────────────────────

class _CustomRule {
  final String themeId;
  final String? countryCode;
  final List<RegExp> patterns;
  _CustomRule(this.themeId, this.countryCode, this.patterns);
}

final Map<String, _CustomRule> _customRules = {};

/// Caracterele speciale în regex — fără '-' (în modul unicode `\-` e eroare).
String _escapeLiteral(String s) => s.replaceAllMapped(RegExp(r'[\\^$.|?*+()\[\]{}/]'), (m) => '\\${m[0]}');

/// Cuvintele-cheie scrise de utilizator: text simplu (nu regex), potrivit la
/// începutul unui cuvânt, fără diferență de majuscule.
RegExp customKeywordPattern(String keyword) =>
    RegExp(r'(?:^|[^\p{L}])' + _escapeLiteral(keyword.trim()), unicode: true, caseSensitive: false);

/// Înregistrează (sau înlocuiește) regulile de detecție ale unei teme
/// adăugate de utilizator.
void registerCustomTheme(String themeId, {String? countryCode, Iterable<String> keywords = const []}) {
  final words = keywords.map((k) => k.trim()).where((k) => k.length >= 2).toSet();
  _customRules[themeId] = _CustomRule(
    themeId,
    countryCode?.toUpperCase(),
    words.map(customKeywordPattern).toList(),
  );
}

void unregisterCustomTheme(String themeId) => _customRules.remove(themeId);

/// Pentru teste.
void clearCustomThemes() => _customRules.clear();

// ── Teme comune (aprobate pe server, sincronizate) ──────────────────────────

final Map<String, _CustomRule> _sharedRules = {};

/// Regulile unei teme comune. Pentru o intrare `builtin` [themeId] e cheia
/// temei incluse (ex. 'grecia') — cuvintele ei se adaugă la cele incluse.
void registerSharedTheme(String themeId, {String? countryCode, Iterable<String> keywords = const []}) {
  final words = keywords.map((k) => k.trim()).where((k) => k.length >= 2).toSet();
  final cc = countryCode?.toUpperCase();
  _sharedRules[themeId] = _CustomRule(
    themeId,
    (cc == null || cc.isEmpty) ? null : cc,
    words.map(customKeywordPattern).toList(),
  );
}

void clearSharedThemes() => _sharedRules.clear();

/// Cuvinte-cheie (fragmente regex, potrivite la începutul unui cuvânt).
const Map<String, List<String>> _keywords = {
  'grecia': [
    'greek', 'greece', 'grecia', 'grecesc', 'greceasc', 'ellinik', 'elliniko', 'ελλην',
    'rebetiko', 'ρεμπέτικ', 'laiko', 'laika', 'λαϊκ', 'zeibekiko', 'ζεϊμπέκικ',
    'bouzouki', 'μπουζούκ', 'nisiotika', 'νησιώτικ', 'skyladiko', 'σκυλάδικ',
  ],
  'turcia': [
    'turkish', 'turkey', 'türkiye', 'turkiye', 'türkçe', 'turkce', r'türk(?!men)', r'turk(?!men)',
    'turcia', 'turcesc', 'turceasc', 'arabesk', 'anadolu', 'anatolian', 'istanbul',
    'karadeniz', 'bağlama', 'baglama', 'türkü',
  ],
  'armenia': [
    'armenian', 'armenia', 'armenesc', 'armeneasc', 'hayeren', 'հայ', 'rabiz', 'duduk', 'yerevan',
  ],
  'iran': [
    'persian', 'iran', 'farsi', 'فارسی', 'ایران', 'persan', 'tehran',
  ],
  'azerbaidjan': [
    'azeri', 'azerbaijan', 'azerbaycan', 'azərbaycan', 'azerbaidjan', 'mugham', 'meyxana', 'meykhana', 'baku', 'bakı',
  ],
  'kurdistan': [
    'kurd', 'kurdî', 'kurdistan', 'کوردی', 'کورد', 'dengbêj', 'stranên',
  ],
  'bosnia': [
    'bosnia', 'bosna', 'bosansk', 'sevdah', 'sevdalink', 'balkan', 'yugo', 'jugo', 'ex-yu', 'exyu',
    'hrvatsk', 'narodn', 'turbo ?folk', 'sarajevo', 'zagreb',
  ],
  'serbia': [
    'serbia', 'serbian', 'srbij', 'srpsk', 'sarbeasc', 'sârbeasc', 'beograd', 'србиј', 'српск', 'београд', 'kolo',
  ],
  'romania': [
    'romania', 'românia', 'romanian', 'romanesc', 'românesc', 'romaneasc', 'româneasc', 'manele', 'muzica populara',
    'muzică populară', 'populara', 'populară', 'etno', 'lautar', 'lăutar', 'hora', 'horă', 'colinde', 'colind', 'bucuresti', 'bucurești',
  ],
  'georgia': [
    'georgian', 'sakartvelo', 'gruzin', 'georgiana', 'georgiană', 'tbilisi', 'suliko', 'ქართ', 'საქართ', 'თბილის',
  ],
  'central asia': [
    'kazakh', 'qazaq', 'uzbek', 'oʻzbek', "o'zbek", 'kyrgyz', 'tajik', 'turkmen', 'türkmen',
    'central asia', 'asia centrala', 'dombra',
  ],
};

final Map<String, List<RegExp>> _keywordPatterns = {
  for (final e in _keywords.entries)
    e.key: e.value.map((k) => RegExp(r'(?:^|[^\p{L}])' + k, unicode: true, caseSensitive: false)).toList(),
};

// Semnale după alfabet / litere specifice unei limbi.
final RegExp _greekScript = RegExp(r'[Ͱ-Ͽἀ-῿]');
final RegExp _georgianScript = RegExp(r'[\u10A0-\u10FF]');
final RegExp _romanianLetters = RegExp(r'[ăĂțȚșȘ]');
final RegExp _armenianScript = RegExp(r'[԰-֏]');
final RegExp _arabicScript = RegExp(r'[؀-ۿ]');
final RegExp _soraniLetters = RegExp(r'[ڕڵێۆە]');
final RegExp _azeriLetters = RegExp(r'[əƏ]');
final RegExp _turkishLetters = RegExp(r'[ğĞıİşŞ]');
final RegExp _kurmanjiLetters = RegExp(r'[êÊ]');
final RegExp _exYuLatin = RegExp(r'[đĐćĆ]');
final RegExp _exYuCyrillic = RegExp(r'[ђјљњћџЂЈЉЊЋЏ]');
final RegExp _centralAsianCyrillic = RegExp(r'[әғқңөұүһіӘҒҚҢӨҰҮҺІ]');

/// Țara indicată de alfabetul/literele dintr-un text, sau null.
String? _scriptSignal(String text) {
  final id = _scriptTheme(text);
  return id == null ? null : themeOwner(id);
}

String? _scriptTheme(String text) {
  if (_greekScript.hasMatch(text)) return 'grecia';
  if (_armenianScript.hasMatch(text)) return 'armenia';
  if (_georgianScript.hasMatch(text)) return 'georgia';
  if (_arabicScript.hasMatch(text)) {
    return _soraniLetters.hasMatch(text) ? 'kurdistan' : 'iran';
  }
  if (_azeriLetters.hasMatch(text)) return 'azerbaidjan';
  if (_kurmanjiLetters.hasMatch(text)) return 'kurdistan';
  if (_turkishLetters.hasMatch(text)) return 'turcia';
  if (_exYuCyrillic.hasMatch(text)) return 'serbia';
  if (_exYuLatin.hasMatch(text)) return 'bosnia';
  if (_romanianLetters.hasMatch(text)) return 'romania';
  if (_centralAsianCyrillic.hasMatch(text)) return 'central asia';
  return null;
}

/// Țara adăugată de utilizator (sau comună) ține locul temei incluse a aceleiași țări.
String themeOwner(String themeId) {
  const own = {'romania': 'RO', 'serbia': 'RS', 'georgia': 'GE'};
  final code = own[themeId];
  return code == null ? themeId : themeForCountryCode(code);
}

Set<String> _keywordHits(String text) {
  final hits = <String>{};
  _keywordPatterns.forEach((themeId, patterns) {
    if (patterns.any((r) => r.hasMatch(text))) hits.add(themeOwner(themeId));
  });
  final userCountries = <String>{};
  for (final rule in _customRules.values) {
    if (rule.countryCode != null) userCountries.add(rule.countryCode!);
    if (rule.patterns.any((r) => r.hasMatch(text))) hits.add(rule.themeId);
  }
  for (final rule in _sharedRules.values) {
    // Țara proprie a utilizatorului bate tema comună a aceleiași țări.
    if (rule.countryCode != null && userCountries.contains(rule.countryCode)) continue;
    if (rule.patterns.any((r) => r.hasMatch(text))) hits.add(rule.themeId);
  }
  return hits;
}

/// Alege tema pentru un playlist după titlu (cuvinte-cheie, pondere mare)
/// și după numele melodiilor (cuvinte-cheie + alfabet/diacritice, câte un
/// vot per melodie). Fără niciun semnal clar -> [kDefaultThemeId] (Grecia).
String detectThemeForPlaylist({required String title, required Iterable<String> songNames}) {
  final scores = <String, int>{};
  void add(String id, int points) => scores[id] = (scores[id] ?? 0) + points;

  final titleHits = _keywordHits(title);
  for (final id in titleHits) {
    add(id, 10);
  }
  final titleScript = _scriptSignal(title);
  if (titleScript != null) add(titleScript, 5);

  int songCount = 0;
  for (final song in songNames) {
    songCount++;
    for (final id in _keywordHits(song)) {
      add(id, 2);
    }
    final script = _scriptSignal(song);
    if (script != null) add(script, 1);
  }

  if (scores.isEmpty) return kDefaultThemeId;
  final best = scores.entries.reduce((a, b) => b.value > a.value ? b : a);

  // Fără indiciu în titlu, semnalul din melodii trebuie să acopere o parte
  // din playlist (~15%) — o singură piesă turcească într-un playlist mare
  // nu schimbă tema.
  final hasTitleSignal = titleHits.isNotEmpty || titleScript != null;
  final threshold = hasTitleSignal ? 1 : max(1, (songCount * 0.15).ceil());
  return best.value >= threshold ? best.key : kDefaultThemeId;
}
