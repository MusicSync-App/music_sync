import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../remote/ethnic_sync.dart';
import 'app_themes.dart' show CountryTheme, appThemes;

const String _kCostumeThemesPrefsKey = 'ms_synced_costume_button_themes_v3';

/// Maps a MusicSync theme ID or display name (Romanian, English, or native)
/// to the canonical Unified Portal / Ethnic House country ID.
String? normalizePortalCountryId(String? raw) {
  if (raw == null) return null;
  final s = raw.trim().toLowerCase();
  if (s.isEmpty) return null;

  // o țară adăugată de utilizator care are costum în portal ('user_ro' -> romania)
  const codes = {'ro': 'romania', 'md': 'romania', 'rs': 'serbia', 'ge': 'georgia', 'gr': 'greece', 'am': 'armenia', 'az': 'azerbaijan',
    'ba': 'bosnia', 'ir': 'iran', 'tr': 'turkey', 'uz': 'central_asia'};
  final code = RegExp(r'^(?:user|c)_([a-z]{2})$').firstMatch(s);
  if (code != null) return codes[code.group(1)];

  final folded = s
      .replaceAll('\u0103', 'a')
      .replaceAll('\u00e2', 'a')
      .replaceAll('\u00ee', 'i')
      .replaceAll('\u0219', 's')
      .replaceAll('\u015f', 's')
      .replaceAll('\u021b', 't')
      .replaceAll('\u0163', 't')
      .replaceAll('\u0161', 's')
      .replaceAll('\u010d', 'c')
      .replaceAll('\u0107', 'c')
      .replaceAll('\u017e', 'z')
      .replaceAll('\u0111', 'd')
      .replaceAll('\u0131', 'i')
      .replaceAll('\u00fc', 'u')
      .replaceAll('\u00f6', 'o')
      .replaceAll('\u00e7', 'c')
      .replaceAll('\u0259', 'e')
      .replaceAll('-', '_')
      .replaceAll(' ', '_');

  const aliases = <String, String>{
    'armenia': 'armenia',
    'azerbaijan': 'azerbaijan',
    'azerbaidjan': 'azerbaijan',
    'bosnia': 'bosnia',
    'bosnia_and_herzegovina': 'bosnia',
    'bosnia_si_hertegovina': 'bosnia',
    'central_asia': 'central_asia',
    'asia_centrala': 'central_asia',
    'uzbekistan': 'central_asia',
    'georgia': 'georgia',
    'greece': 'greece',
    'grecia': 'greece',
    'iran': 'iran',
    'persia': 'iran',
    'kurdistan': 'kurdistan',
    'romania': 'romania',
    'serbia': 'serbia',
    'sarbia': 'serbia',
    'turkey': 'turkey',
    'turcia': 'turkey',
  };
  return aliases[folded];
}

Color _parseHexColor(String? hex, Color fallback) {
  if (hex == null) return fallback;
  final clean = hex.trim().replaceFirst('#', '');
  if (clean.length == 6) {
    final v = int.tryParse(clean, radix: 16);
    if (v != null) return Color(0xFF000000 | v);
  }
  if (clean.length == 8) {
    final v = int.tryParse(clean, radix: 16);
    if (v != null) return Color(v);
  }
  return fallback;
}

String _toHexColor(Color c) {
  final r = (c.r * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final g = (c.g * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  final b = (c.b * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#$r$g$b'.toUpperCase();
}

/// Visual button theme derived from a country's selected traditional costume
/// in Unified Portal & Ethnic House. Read-only in MusicSync.
class CostumeButtonTheme {
  final String country;
  final String costumeId;
  final String costumeName;
  final String nativeName;
  final Color background;
  final Color foreground;
  final Color accent;
  final Color accentForeground;
  final Color secondary;
  final Color border;
  final String pattern; // 'braid' | 'stitch' | 'stripes'
  final String motif; // 'tree' | 'star' | 'lozenge' | ...

  /// The costume's own ornament and the weave of its cloth, designed once for
  /// all three apps (ethnicFramework packages/game/public/js/costume-theme.js).
  /// Empty: read from the pattern, the motif and the country.
  final String ornament;
  final String texture; // '' | 'pleats' | 'bands' | 'stripes' | 'ikat' | 'check'
  final String garmentCut; // 'skirt' | 'robe' | 'trousers' | 'foustanella'
  final String? garmentHead; // 'fez' | 'farion' | 'papakhi' | 'doppi' | ...
  final bool garmentApron;
  final String? garmentStyle; // e.g. 'striped'
  final Color shirtColor;
  final Color vestColor;
  final Color skirtColor;
  final Color sashColor;
  final Color headColor;

  const CostumeButtonTheme({
    required this.country,
    required this.costumeId,
    required this.costumeName,
    required this.nativeName,
    required this.background,
    required this.foreground,
    required this.accent,
    required this.accentForeground,
    required this.secondary,
    required this.border,
    required this.pattern,
    this.motif = 'lozenge',
    this.ornament = '',
    this.texture = '',
    this.garmentCut = 'skirt',
    this.garmentHead,
    this.garmentApron = true,
    this.garmentStyle,
    this.shirtColor = const Color(0xFFF3EEE2),
    Color? vestColor,
    Color? skirtColor,
    Color? sashColor,
    Color? headColor,
  })  : vestColor = vestColor ?? background,
        skirtColor = skirtColor ?? secondary,
        sashColor = sashColor ?? accent,
        headColor = headColor ?? accent;

  /// Bilingual label showing both the native-language name and English name.
  String get displayLabel {
    final nat = nativeName.trim();
    final en = costumeName.trim();
    if (nat.isEmpty) return en;
    if (en.isEmpty || nat.toLowerCase() == en.toLowerCase()) {
      return nat;
    }
    return '$nat \u00b7 $en';
  }

  /// Resolves the specific ornamental embroidery style for this costume so
  /// each country's buttons look unmistakably crafted from its folk dress.
  String get effectiveOrnament {
    if (ornament.isNotEmpty) return ornament;
    if (pattern == 'stripes' || garmentStyle == 'striped') return 'stripes';
    if (motif == 'tree') return 'tree';
    if (motif == 'star') return 'star';
    if (garmentCut == 'foustanella' || country == 'greece') return 'meander';
    if (country == 'georgia' || costumeId.contains('chokha') || garmentHead == 'papakhi') {
      return 'chokha';
    }
    if (country == 'azerbaijan' || country == 'iran') return 'buta';
    if (country == 'armenia') return 'taraz';
    if (country == 'kurdistan') return 'kurd_coin';
    if (country == 'turkey') return 'turkey_braid';
    if (country == 'bosnia' || pattern == 'braid') return 'bosnia_braid';
    if (country == 'serbia') return 'star';
    if (country == 'romania') return 'tree';
    return 'lozenge';
  }

  /// Human-readable pattern badge label.
  String get ornamentLabel {
    switch (effectiveOrnament) {
      case 'meander':
        return garmentCut == 'foustanella' ? 'Greek meander & pleats' : 'Greek meander & braid';
      case 'tree':
        return 'Cross-stitch \u00b7 alti\u021b\u0103';
      case 'star':
        return 'Cross-stitch \u00b7 folk star';
      case 'chokha':
        return 'Chokha gazyr & braid';
      case 'buta':
        return 'Gilded buta filigree';
      case 'taraz':
        return 'Taraz gold diamond braid';
      case 'kurd_coin':
        return 'Gold coin & sash trim';
      case 'turkey_braid':
        return 'S\u0131rma gold braid';
      case 'bosnia_braid':
        return 'Jelek gold soutache';
      case 'stripes':
        return 'Woven ikat / striped hem';
      case 'fringe':
        return 'Coins & long fringes';
      case 'rose':
        return 'Embroidered flowers';
      case 'wave':
        return 'Waves of the islands';
      default:
        return 'Folk cross-stitch';
    }
  }

  /// Background suitable for icon buttons where icons expect a rich fill.
  Color get iconFill => background.computeLuminance() > 0.52 ? accent : background;
  Color get iconForeground => background.computeLuminance() > 0.52 ? accentForeground : foreground;
  Color get iconBorder => background.computeLuminance() > 0.52 ? background : border;

  factory CostumeButtonTheme.fromApiCountry(Map<String, dynamic> entry) {
    final country = '${entry['country'] ?? ''}'.trim();
    final sel = entry['selected'] is Map
        ? Map<String, dynamic>.from(entry['selected'] as Map)
        : const <String, dynamic>{};
    final bt = sel['buttonTheme'] is Map
        ? Map<String, dynamic>.from(sel['buttonTheme'] as Map)
        : const <String, dynamic>{};
    final g = sel['garment'] is Map
        ? Map<String, dynamic>.from(sel['garment'] as Map)
        : const <String, dynamic>{};
    final c = sel['colors'] is Map
        ? Map<String, dynamic>.from(sel['colors'] as Map)
        : const <String, dynamic>{};
    final fallback = kDefaultCostumeButtonThemes[country];
    final bg = _parseHexColor(bt['background'] as String?, fallback?.background ?? const Color(0xFF2B1E1A));
    final fg = _parseHexColor(bt['foreground'] as String?, fallback?.foreground ?? const Color(0xFFFFFBF2));
    final acc = _parseHexColor(bt['accent'] as String?, fallback?.accent ?? const Color(0xFFC9A13B));
    final accFg = _parseHexColor(bt['accentForeground'] as String?, fallback?.accentForeground ?? const Color(0xFFFFFBF2));
    final sec = _parseHexColor(bt['secondary'] as String?, fallback?.secondary ?? const Color(0xFF8F241C));
    final brd = _parseHexColor(bt['border'] as String?, fallback?.border ?? const Color(0xFFC9A13B));

    return CostumeButtonTheme(
      country: country,
      costumeId: '${entry['selectedId'] ?? sel['id'] ?? fallback?.costumeId ?? ''}',
      costumeName: '${sel['name'] ?? fallback?.costumeName ?? 'Traditional costume'}',
      nativeName: '${sel['nativeName'] ?? sel['name'] ?? fallback?.nativeName ?? ''}',
      background: bg,
      foreground: fg,
      accent: acc,
      accentForeground: accFg,
      secondary: sec,
      border: brd,
      pattern: '${bt['pattern'] ?? fallback?.pattern ?? 'stitch'}',
      motif: '${bt['motif'] ?? fallback?.motif ?? 'lozenge'}',
      ornament: '${bt['ornament'] ?? ''}',
      texture: '${bt['texture'] ?? ''}',
      garmentCut: '${g['cut'] ?? fallback?.garmentCut ?? 'skirt'}',
      garmentHead: g.containsKey('head') ? g['head'] as String? : fallback?.garmentHead,
      garmentApron: g['apron'] is bool ? g['apron'] as bool : (fallback?.garmentApron ?? true),
      garmentStyle: g.containsKey('style') ? g['style'] as String? : fallback?.garmentStyle,
      shirtColor: _parseHexColor(c['shirt'] as String?, fallback?.shirtColor ?? const Color(0xFFF3EEE2)),
      vestColor: _parseHexColor(c['vest'] as String?, fallback?.vestColor ?? bg),
      skirtColor: _parseHexColor(c['skirt'] as String?, fallback?.skirtColor ?? sec),
      sashColor: _parseHexColor(c['sash'] as String? ?? c['apron'] as String?, fallback?.sashColor ?? acc),
      headColor: _parseHexColor(c['head'] as String?, fallback?.headColor ?? acc),
    );
  }

  factory CostumeButtonTheme.fromJson(Map<String, dynamic> m) {
    final country = '${m['country'] ?? ''}'.trim();
    final fallback = kDefaultCostumeButtonThemes[country];
    final bg = _parseHexColor(m['background'] as String?, fallback?.background ?? const Color(0xFF2B1E1A));
    final acc = _parseHexColor(m['accent'] as String?, fallback?.accent ?? const Color(0xFFC9A13B));
    final sec = _parseHexColor(m['secondary'] as String?, fallback?.secondary ?? const Color(0xFF8F241C));
    return CostumeButtonTheme(
      country: country,
      costumeId: '${m['costumeId'] ?? fallback?.costumeId ?? ''}',
      costumeName: '${m['costumeName'] ?? fallback?.costumeName ?? 'Traditional costume'}',
      nativeName: '${m['nativeName'] ?? fallback?.nativeName ?? ''}',
      background: bg,
      foreground: _parseHexColor(m['foreground'] as String?, fallback?.foreground ?? const Color(0xFFFFFBF2)),
      accent: acc,
      accentForeground: _parseHexColor(m['accentForeground'] as String?, fallback?.accentForeground ?? const Color(0xFFFFFBF2)),
      secondary: sec,
      border: _parseHexColor(m['border'] as String?, fallback?.border ?? const Color(0xFFC9A13B)),
      pattern: '${m['pattern'] ?? fallback?.pattern ?? 'stitch'}',
      motif: '${m['motif'] ?? fallback?.motif ?? 'lozenge'}',
      ornament: '${m['ornament'] ?? ''}',
      texture: '${m['texture'] ?? ''}',
      garmentCut: '${m['garmentCut'] ?? fallback?.garmentCut ?? 'skirt'}',
      garmentHead: m.containsKey('garmentHead') ? m['garmentHead'] as String? : fallback?.garmentHead,
      garmentApron: m['garmentApron'] is bool ? m['garmentApron'] as bool : (fallback?.garmentApron ?? true),
      garmentStyle: m.containsKey('garmentStyle') ? m['garmentStyle'] as String? : fallback?.garmentStyle,
      shirtColor: _parseHexColor(m['shirtColor'] as String?, fallback?.shirtColor ?? const Color(0xFFF3EEE2)),
      vestColor: _parseHexColor(m['vestColor'] as String?, fallback?.vestColor ?? bg),
      skirtColor: _parseHexColor(m['skirtColor'] as String?, fallback?.skirtColor ?? sec),
      sashColor: _parseHexColor(m['sashColor'] as String?, fallback?.sashColor ?? acc),
      headColor: _parseHexColor(m['headColor'] as String?, fallback?.headColor ?? acc),
    );
  }

  Map<String, dynamic> toJson() => {
        'country': country,
        'costumeId': costumeId,
        'costumeName': costumeName,
        'nativeName': nativeName,
        'background': _toHexColor(background),
        'foreground': _toHexColor(foreground),
        'accent': _toHexColor(accent),
        'accentForeground': _toHexColor(accentForeground),
        'secondary': _toHexColor(secondary),
        'border': _toHexColor(border),
        'pattern': pattern,
        'motif': motif,
        'ornament': ornament,
        'texture': texture,
        'garmentCut': garmentCut,
        'garmentHead': garmentHead,
        'garmentApron': garmentApron,
        'garmentStyle': garmentStyle,
        'shirtColor': _toHexColor(shirtColor),
        'vestColor': _toHexColor(vestColor),
        'skirtColor': _toHexColor(skirtColor),
        'sashColor': _toHexColor(sashColor),
        'headColor': _toHexColor(headColor),
      };

  @override
  bool operator ==(Object other) =>
      other is CostumeButtonTheme &&
      other.country == country &&
      other.costumeId == costumeId &&
      other.costumeName == costumeName &&
      other.nativeName == nativeName &&
      other.background == background &&
      other.foreground == foreground &&
      other.accent == accent &&
      other.secondary == secondary &&
      other.border == border &&
      other.pattern == pattern &&
      other.motif == motif &&
      other.ornament == ornament &&
      other.texture == texture &&
      other.garmentCut == garmentCut &&
      other.garmentHead == garmentHead &&
      other.garmentApron == garmentApron &&
      other.garmentStyle == garmentStyle &&
      other.shirtColor == shirtColor &&
      other.vestColor == vestColor &&
      other.skirtColor == skirtColor &&
      other.sashColor == sashColor &&
      other.headColor == headColor;

  @override
  int get hashCode => Object.hash(
        country,
        costumeId,
        costumeName,
        nativeName,
        background,
        foreground,
        accent,
        secondary,
        border,
        pattern,
        motif,
        garmentCut,
        garmentHead,
        garmentApron,
        garmentStyle,
        shirtColor,
        vestColor,
        skirtColor,
        sashColor,
        headColor,
      );
}

/// Built-in offline defaults matching the exact default costumes in Ethnic House
/// & Unified Portal for all 11 countries.
const Map<String, CostumeButtonTheme> kDefaultCostumeButtonThemes = {
  'armenia': CostumeButtonTheme(
    country: 'armenia',
    costumeId: 'taraz',
    costumeName: 'Taraz',
    nativeName: '\u054f\u0561\u0580\u0561\u0566',
    background: Color(0xFF8E1B22),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFFE8D8B0),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'skirt',
    garmentHead: 'coincap',
    garmentApron: true,
    shirtColor: Color(0xFFF6EFE0),
    vestColor: Color(0xFF8E1B22),
    skirtColor: Color(0xFF6B141A),
    sashColor: Color(0xFFC9A13B),
    headColor: Color(0xFF8E1B22),
  ),
  'azerbaijan': CostumeButtonTheme(
    country: 'azerbaijan',
    costumeId: 'arxaliq',
    costumeName: 'Arkhalig and kalaghayi',
    nativeName: 'Arxal\u0131q v\u0259 k\u0259la\u011fay\u0131',
    background: Color(0xFF5A1E3A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFF2A2A5A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'skirt',
    garmentHead: 'scarf',
    garmentApron: false,
    shirtColor: Color(0xFFF6F1E6),
    vestColor: Color(0xFF5A1E3A),
    skirtColor: Color(0xFF2A2A5A),
    sashColor: Color(0xFFC9A13B),
    headColor: Color(0xFFD9A640),
  ),
  'bosnia': CostumeButtonTheme(
    country: 'bosnia',
    costumeId: 'dimije-jelek',
    costumeName: 'Dimije and jelek',
    nativeName: 'Dimije, jelek i fes',
    background: Color(0xFF5A1A2A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFF7A3A5A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'trousers',
    garmentHead: 'fez',
    garmentApron: false,
    shirtColor: Color(0xFFF6F0E4),
    vestColor: Color(0xFF5A1A2A),
    skirtColor: Color(0xFF7A3A5A),
    sashColor: Color(0xFFC9A13B),
    headColor: Color(0xFF9C1E26),
  ),
  'central_asia': CostumeButtonTheme(
    country: 'central_asia',
    costumeId: 'chopon-doppi',
    costumeName: 'Chapan and doppi',
    nativeName: "Chopon va do'ppi",
    background: Color(0xFF2A3A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFD4A020),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFFC8202A),
    border: Color(0xFFD4A020),
    pattern: 'stripes',
    motif: 'lozenge',
    garmentCut: 'robe',
    garmentHead: 'doppi',
    garmentApron: false,
    shirtColor: Color(0xFFF4EFE4),
    vestColor: Color(0xFF2A3A8A),
    skirtColor: Color(0xFF2A3A8A),
    sashColor: Color(0xFFC8202A),
    headColor: Color(0xFF181C24),
  ),
  'georgia': CostumeButtonTheme(
    country: 'georgia',
    costumeId: 'chokha-costume',
    costumeName: 'Chokha',
    nativeName: '\u10e9\u10dd\u10ee\u10d0',
    background: Color(0xFF1E1A1A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFD2CCC2),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFF7B2028),
    border: Color(0xFFC2B9AA),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'robe',
    garmentHead: 'papakhi',
    garmentApron: false,
    shirtColor: Color(0xFFF5F1E8),
    vestColor: Color(0xFF1E1A1A),
    skirtColor: Color(0xFF242020),
    sashColor: Color(0xFF8A222A),
    headColor: Color(0xFF2D2522),
  ),
  'greece': CostumeButtonTheme(
    country: 'greece',
    costumeId: 'foustanella',
    costumeName: 'Foustanella',
    nativeName: '\u03a6\u03bf\u03c5\u03c3\u03c4\u03b1\u03bd\u03ad\u03bb\u03b1',
    background: Color(0xFF1E2A55),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFD4A838),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFFF4F0E6),
    border: Color(0xFFB3202A),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'foustanella',
    garmentHead: 'farion',
    garmentApron: false,
    shirtColor: Color(0xFFF8F5EE),
    vestColor: Color(0xFF1E2A55),
    skirtColor: Color(0xFFF4F0E6),
    sashColor: Color(0xFFB3202A),
    headColor: Color(0xFFB3202A),
  ),
  'iran': CostumeButtonTheme(
    country: 'iran',
    costumeId: 'qashqai-dress',
    costumeName: 'Qashqai festive dress',
    nativeName: '\u0644\u0628\u0627\u0633 \u0642\u0634\u0642\u0627\u06cc\u06cc',
    background: Color(0xFF2A4A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFD9A640),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFFC8202A),
    border: Color(0xFFC8202A),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'skirt',
    garmentHead: 'scarf',
    garmentApron: false,
    shirtColor: Color(0xFFF7F1E5),
    vestColor: Color(0xFF2A4A8A),
    skirtColor: Color(0xFFC8202A),
    sashColor: Color(0xFFD9A640),
    headColor: Color(0xFFF4E4BA),
  ),
  'kurdistan': CostumeButtonTheme(
    country: 'kurdistan',
    costumeId: 'kiras-fistan',
    costumeName: 'Kiras and fistan',
    nativeName: 'Kiras \u00fb fistan',
    background: Color(0xFF5A2A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFF8C36A8),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'skirt',
    garmentHead: 'coincap',
    garmentApron: false,
    shirtColor: Color(0xFFF6EFE6),
    vestColor: Color(0xFF421C68),
    skirtColor: Color(0xFF5A2A8A),
    sashColor: Color(0xFFC9A13B),
    headColor: Color(0xFFC9A13B),
  ),
  'romania': CostumeButtonTheme(
    country: 'romania',
    costumeId: 'costum-popular',
    costumeName: 'Folk costume of Bukovina: ie and catrin\u021b\u0103',
    nativeName: 'Port popular din Bucovina',
    background: Color(0xFFF2ECDF),
    foreground: Color(0xFF1B1410),
    accent: Color(0xFFB3202A),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF1A1414),
    border: Color(0xFFB3202A),
    pattern: 'stitch',
    motif: 'tree',
    garmentCut: 'skirt',
    garmentHead: 'scarf',
    garmentApron: true,
    shirtColor: Color(0xFFF7F2E7),
    vestColor: Color(0xFF7B2026),
    skirtColor: Color(0xFF1D1716),
    sashColor: Color(0xFFB3202A),
    headColor: Color(0xFFF4EFE4),
  ),
  'serbia': CostumeButtonTheme(
    country: 'serbia',
    costumeId: 'narodna-nosnja',
    costumeName: '\u0160umadija folk costume',
    nativeName: '\u0428\u0443\u043c\u0430\u0434\u0438\u0458\u0441\u043a\u0430 \u043d\u0430\u0440\u043e\u0434\u043d\u0430 \u043d\u043e\u0448\u045a\u0430',
    background: Color(0xFFF3EEE2),
    foreground: Color(0xFF1B1410),
    accent: Color(0xFFB3202A),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF1A1414),
    border: Color(0xFFB3202A),
    pattern: 'stitch',
    motif: 'star',
    garmentCut: 'skirt',
    garmentHead: 'scarf',
    garmentApron: true,
    shirtColor: Color(0xFFF7F3E8),
    vestColor: Color(0xFF8C1E26),
    skirtColor: Color(0xFF281D1A),
    sashColor: Color(0xFFB3202A),
    headColor: Color(0xFFF3EEE2),
  ),
  'turkey': CostumeButtonTheme(
    country: 'turkey',
    costumeId: 'salvar-cepken',
    costumeName: '\u015ealvar and cepken',
    nativeName: '\u015ealvar ve cepken',
    background: Color(0xFF7A1E22),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFF1B1410),
    secondary: Color(0xFF3A2A4A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
    garmentCut: 'trousers',
    garmentHead: 'fez',
    garmentApron: false,
    shirtColor: Color(0xFFF6EFE2),
    vestColor: Color(0xFF7A1E22),
    skirtColor: Color(0xFF3A2A4A),
    sashColor: Color(0xFFC9A13B),
    headColor: Color(0xFF9C1E26),
  ),
};

/// Custom Material OutlinedBorder that paints each country's authentic
/// traditional costume embroidery & garment trim onto every button in MusicSync.
class TraditionalButtonBorder extends OutlinedBorder {
  final CostumeButtonTheme theme;
  final double borderRadius;
  final bool subtle;
  final bool compact;
  final Color? overrideBorderColor;

  const TraditionalButtonBorder({
    required this.theme,
    this.borderRadius = 12,
    this.subtle = false,
    this.compact = false,
    this.overrideBorderColor,
    super.side = BorderSide.none,
  });

  Color get _primaryBorder => overrideBorderColor ?? theme.border;

  @override
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(subtle ? 1.5 : 2.2);

  @override
  ShapeBorder scale(double t) => TraditionalButtonBorder(
        theme: theme,
        borderRadius: borderRadius * t,
        subtle: subtle,
        compact: compact,
        overrideBorderColor: overrideBorderColor,
        side: side.scale(t),
      );

  @override
  OutlinedBorder copyWith({BorderSide? side}) => TraditionalButtonBorder(
        theme: theme,
        borderRadius: borderRadius,
        subtle: subtle,
        compact: compact,
        overrideBorderColor: overrideBorderColor,
        side: side ?? this.side,
      );

  @override
  ShapeBorder? lerpFrom(ShapeBorder? a, double t) {
    if (a is TraditionalButtonBorder) {
      return TraditionalButtonBorder(
        theme: t < 0.5 ? a.theme : theme,
        borderRadius: lerpDouble(a.borderRadius, borderRadius, t) ?? borderRadius,
        subtle: t < 0.5 ? a.subtle : subtle,
        compact: t < 0.5 ? a.compact : compact,
        overrideBorderColor: Color.lerp(a.overrideBorderColor, overrideBorderColor, t),
        side: BorderSide.lerp(a.side, side, t),
      );
    }
    return super.lerpFrom(a, t);
  }

  @override
  ShapeBorder? lerpTo(ShapeBorder? b, double t) {
    if (b is TraditionalButtonBorder) {
      return TraditionalButtonBorder(
        theme: t < 0.5 ? theme : b.theme,
        borderRadius: lerpDouble(borderRadius, b.borderRadius, t) ?? borderRadius,
        subtle: t < 0.5 ? subtle : b.subtle,
        compact: t < 0.5 ? compact : b.compact,
        overrideBorderColor: Color.lerp(overrideBorderColor, b.overrideBorderColor, t),
        side: BorderSide.lerp(side, b.side, t),
      );
    }
    return super.lerpTo(b, t);
  }

  RRect _rrect(Rect rect, [double inset = 0]) {
    final r = math.max(0.0, borderRadius - inset);
    return RRect.fromRectAndRadius(rect.deflate(inset), Radius.circular(r));
  }

  @override
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect, subtle ? 1.5 : 2.2));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (rect.width <= 6 || rect.height <= 6) return;

    final outerAlpha = subtle ? 0.80 : 0.98;
    final trimAlpha = subtle ? 0.62 : 0.94;
    final outerColor = _primaryBorder.withValues(alpha: outerAlpha);
    final accentColor = theme.accent.withValues(alpha: trimAlpha);
    final secColor = theme.secondary.withValues(alpha: subtle ? 0.55 : 0.88);
    final lightFill = theme.background.computeLuminance() > 0.5;
    final metallic = (overrideBorderColor ?? (lightFill ? theme.border : theme.accent)).withValues(alpha: trimAlpha);

    if (theme.texture.isNotEmpty && !subtle && !compact) _paintTexture(canvas, rect);

    // 1. Outer woven/embroidered border frame
    final outerStroke = subtle ? 1.5 : 2.1;
    final outerPaint = Paint()
      ..color = outerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = outerStroke;
    canvas.drawRRect(_rrect(rect, outerStroke / 2), outerPaint);

    // Subtle inner bevel highlight for textile depth
    if (!subtle && rect.width > 22 && rect.height > 20) {
      final innerLine = Paint()
        ..color = (lightFill ? Colors.black : Colors.white).withValues(alpha: 0.14)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8;
      canvas.drawRRect(_rrect(rect, outerStroke + 0.9), innerLine);
    }

    final ornament = theme.effectiveOrnament;
    final isWide = !compact && rect.width >= 76 && rect.height >= 30;

    if (!isWide) {
      _paintCompactOrnament(canvas, rect, ornament, outerColor, accentColor, secColor, metallic);
      return;
    }

    switch (ornament) {
      case 'fringe':
        _paintFringe(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'rose':
        _paintRoses(canvas, rect, accentColor, secColor);
        break;
      case 'wave':
        _paintWaves(canvas, rect, accentColor, secColor);
        break;
      case 'meander':
        _paintMeander(canvas, rect, outerColor, accentColor, secColor);
        break;
      case 'tree':
        _paintRomanianTree(canvas, rect, accentColor, secColor);
        break;
      case 'star':
        _paintSerbianStar(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'chokha':
        _paintGeorgianChokha(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'buta':
        _paintButaFiligree(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'taraz':
        _paintArmenianTaraz(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'kurd_coin':
        _paintKurdishCoin(canvas, rect, accentColor, secColor, metallic);
        break;
      case 'stripes':
        _paintWovenStripes(canvas, rect, accentColor, secColor);
        break;
      case 'turkey_braid':
        _paintSoutacheBraid(canvas, rect, accentColor, secColor, metallic, tulipClasps: true);
        break;
      case 'bosnia_braid':
        _paintSoutacheBraid(canvas, rect, accentColor, secColor, metallic, tulipClasps: false);
        break;
      default:
        _paintLozengeStitch(canvas, rect, accentColor, secColor);
        break;
    }
  }

  void _paintCompactOrnament(
    Canvas canvas,
    Rect rect,
    String ornament,
    Color outerColor,
    Color accentColor,
    Color secColor,
    Color metallic,
  ) {
    if (rect.width < 24 || rect.height < 24) return;
    final innerRing = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.35 : 0.60)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    canvas.drawRRect(_rrect(rect, 3.8), innerRing);

    if (ornament == 'stripes') {
      canvas.save();
      canvas.clipRRect(_rrect(rect, 1.8));
      final band = Paint()..color = accentColor.withValues(alpha: subtle ? 0.45 : 0.8);
      canvas.drawRect(Rect.fromLTWH(rect.left + 1.8, rect.top, 2.6, rect.height), band);
      canvas.drawRect(Rect.fromLTWH(rect.right - 4.4, rect.top, 2.6, rect.height), band);
      canvas.restore();
      return;
    }

    if (ornament == 'chokha') {
      final bar = Paint()
        ..color = metallic
        ..strokeWidth = 1.4
        ..strokeCap = StrokeCap.round;
      for (final dy in [-4.5, 0.0, 4.5]) {
        canvas.drawLine(Offset(rect.left + 3.2, rect.center.dy + dy), Offset(rect.left + 6.4, rect.center.dy + dy), bar);
        canvas.drawLine(Offset(rect.right - 6.4, rect.center.dy + dy), Offset(rect.right - 3.2, rect.center.dy + dy), bar);
      }
      return;
    }

    final fill = Paint()..color = metallic;
    final dot = Paint()..color = secColor;
    if (ornament == 'tree' || ornament == 'star' || ornament == 'lozenge' || ornament == 'taraz') {
      _drawDiamond(canvas, Offset(rect.center.dx, rect.top + 3.4), 2.1, fill);
      _drawDiamond(canvas, Offset(rect.center.dx, rect.bottom - 3.4), 2.1, fill);
      _drawDiamond(canvas, Offset(rect.left + 3.4, rect.center.dy), 2.1, fill);
      _drawDiamond(canvas, Offset(rect.right - 3.4, rect.center.dy), 2.1, fill);
    } else {
      for (final p in [
        Offset(rect.center.dx, rect.top + 3.5),
        Offset(rect.center.dx, rect.bottom - 3.5),
        Offset(rect.left + 3.5, rect.center.dy),
        Offset(rect.right - 3.5, rect.center.dy),
      ]) {
        canvas.drawCircle(p, 1.9, fill);
        canvas.drawCircle(p, 0.75, dot);
      }
    }
  }

  /// Greece: crisp Greek meander (key) fretwork along top/bottom + foustanella pleat ridges
  void _paintMeander(Canvas canvas, Rect rect, Color outerColor, Color accentColor, Color secColor) {
    if (!subtle && theme.texture.isEmpty && theme.garmentCut == 'foustanella') {
      canvas.save();
      canvas.clipRRect(_rrect(rect, 2.0));
      final pleatPaint = Paint()
        ..color = secColor.withValues(alpha: 0.14)
        ..strokeWidth = 1.0;
      for (double x = rect.left + 12; x < rect.right - 10; x += 9) {
        canvas.drawLine(Offset(x, rect.top + 6), Offset(x, rect.bottom - 6), pleatPaint);
      }
      canvas.restore();
    }

    final keyPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.square;
    final startX = rect.left + math.max(13.0, borderRadius);
    final endX = rect.right - math.max(13.0, borderRadius);
    const unit = 12.0;

    for (final isTop in [true, false]) {
      final yOuter = isTop ? rect.top + 3.4 : rect.bottom - 3.4;
      final dir = isTop ? 1.0 : -1.0;
      final path = Path();
      bool started = false;
      for (double x = startX; x + unit <= endX; x += unit) {
        if (!started) {
          path.moveTo(x, yOuter + dir * 2.8);
          started = true;
        }
        path.lineTo(x, yOuter);
        path.lineTo(x + 6.5, yOuter);
        path.lineTo(x + 6.5, yOuter + dir * 2.8);
        path.lineTo(x + 3.8, yOuter + dir * 2.8);
        path.moveTo(x + 8.6, yOuter + dir * 2.8);
        path.lineTo(x + unit, yOuter + dir * 2.8);
      }
      if (started) canvas.drawPath(path, keyPaint);
    }
    _drawSideRosettes(canvas, rect, accentColor, outerColor);
  }

  /// Romania: authentic Bukovina / ie cross-stitch fir-tree / chevron altita motifs
  void _paintRomanianTree(Canvas canvas, Rect rect, Color accentColor, Color secColor) {
    final redPaint = Paint()..color = accentColor;
    final blackPaint = Paint()
      ..color = secColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round;

    final startX = rect.left + math.max(14.0, borderRadius);
    final endX = rect.right - math.max(14.0, borderRadius);
    const step = 12.0;
    for (double x = startX; x <= endX; x += step) {
      canvas.drawLine(Offset(x - 3.0, rect.top + 5.8), Offset(x, rect.top + 2.8), blackPaint);
      canvas.drawLine(Offset(x + 3.0, rect.top + 5.8), Offset(x, rect.top + 2.8), blackPaint);
      _drawDiamond(canvas, Offset(x, rect.top + 5.6), 1.7, redPaint);
      canvas.drawLine(Offset(x - 3.0, rect.bottom - 5.8), Offset(x, rect.bottom - 2.8), blackPaint);
      canvas.drawLine(Offset(x + 3.0, rect.bottom - 5.8), Offset(x, rect.bottom - 2.8), blackPaint);
      _drawDiamond(canvas, Offset(x, rect.bottom - 5.6), 1.7, redPaint);
    }

    if (!subtle) {
      final barA = Paint()..color = accentColor.withValues(alpha: 0.85);
      final barB = Paint()..color = secColor.withValues(alpha: 0.78);
      final h = math.max(8.0, rect.height - 16);
      final y0 = rect.center.dy - h / 2;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left + 4.0, y0, 2.2, h), const Radius.circular(1)), barA);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left + 7.0, y0 + 2, 1.3, h - 4), const Radius.circular(1)), barB);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.right - 6.2, y0, 2.2, h), const Radius.circular(1)), barA);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.right - 8.3, y0 + 2, 1.3, h - 4), const Radius.circular(1)), barB);
    }
  }

  /// Serbia: Sumadija 8-point folk star cross-stitch & jelek studs
  void _paintSerbianStar(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    final starStroke = Paint()
      ..color = accentColor
      ..strokeWidth = 1.2
      ..strokeCap = StrokeCap.round;
    final coreFill = Paint()..color = secColor;

    final startX = rect.left + math.max(15.0, borderRadius);
    final endX = rect.right - math.max(15.0, borderRadius);
    const step = 14.0;
    for (double x = startX; x <= endX; x += step) {
      for (final y in [rect.top + 4.4, rect.bottom - 4.4]) {
        const r = 2.6;
        canvas.drawLine(Offset(x - r, y), Offset(x + r, y), starStroke);
        canvas.drawLine(Offset(x, y - r), Offset(x, y + r), starStroke);
        canvas.drawLine(Offset(x - r * 0.7, y - r * 0.7), Offset(x + r * 0.7, y + r * 0.7), starStroke);
        canvas.drawLine(Offset(x - r * 0.7, y + r * 0.7), Offset(x + r * 0.7, y - r * 0.7), starStroke);
        canvas.drawCircle(Offset(x, y), 1.0, coreFill);
      }
    }
    _drawSideRosettes(canvas, rect, accentColor, secColor);
  }

  /// Georgia: iconic Chokha silver/gold gazyr (cartridge pocket) rows flanking both sides
  void _paintGeorgianChokha(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    final innerFrame = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.38 : 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9;
    canvas.drawRRect(_rrect(rect, 4.0), innerFrame);

    final capPaint = Paint()..color = metallic;
    final bodyPaint = Paint()..color = secColor.withValues(alpha: subtle ? 0.5 : 0.9);
    final count = rect.height >= 42 ? 4 : 3;
    final span = math.min(rect.height - 14.0, count * 5.6);
    final yStart = rect.center.dy - span / 2 + 1.5;
    final gap = count > 1 ? (span - 3.0) / (count - 1) : 0.0;

    for (int i = 0; i < count; i++) {
      final y = yStart + i * gap;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.left + 4.5, y - 1.3, 6.2, 2.6), const Radius.circular(1.1)), bodyPaint);
      canvas.drawCircle(Offset(rect.left + 5.2, y), 1.35, capPaint);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(rect.right - 10.7, y - 1.3, 6.2, 2.6), const Radius.circular(1.1)), bodyPaint);
      canvas.drawCircle(Offset(rect.right - 5.2, y), 1.35, capPaint);
    }

    _drawDiamond(canvas, Offset(rect.center.dx, rect.top + 4.0), 2.3, capPaint);
    _drawDiamond(canvas, Offset(rect.center.dx, rect.bottom - 4.0), 2.3, capPaint);
  }

  /// Azerbaijan & Iran: gilded buta (paisley teardrop) corner emblems & scalloped filigree
  void _paintButaFiligree(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    final innerLine = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.38 : 0.62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.95;
    canvas.drawRRect(_rrect(rect, 4.0), innerLine);

    final butaFill = Paint()..color = metallic;
    final butaCore = Paint()..color = secColor;
    for (final isLeft in [true, false]) {
      final cx = isLeft ? rect.left + 9.0 : rect.right - 9.0;
      final cy = rect.center.dy;
      final dir = isLeft ? 1.0 : -1.0;
      final p = Path()
        ..moveTo(cx, cy - 4.2)
        ..quadraticBezierTo(cx + dir * 3.5, cy - 1.5, cx + dir * 2.4, cy + 2.2)
        ..quadraticBezierTo(cx, cy + 4.4, cx - dir * 2.4, cy + 2.0)
        ..quadraticBezierTo(cx - dir * 2.8, cy - 1.4, cx, cy - 4.2)
        ..close();
      canvas.drawPath(p, butaFill);
      canvas.drawCircle(Offset(cx, cy + 0.6), 1.1, butaCore);
    }

    final startX = rect.left + math.max(18.0, borderRadius + 4);
    final endX = rect.right - math.max(18.0, borderRadius + 4);
    for (double x = startX; x <= endX; x += 10.0) {
      canvas.drawCircle(Offset(x, rect.top + 4.0), 1.25, butaFill);
      canvas.drawCircle(Offset(x, rect.bottom - 4.0), 1.25, butaFill);
    }
  }

  /// Armenia: Taraz stepped diamond medallions & golden velvet double braid
  void _paintArmenianTaraz(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    final braid = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.42 : 0.68)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawRRect(_rrect(rect, 4.0), braid);

    final gold = Paint()..color = metallic;
    final ivory = Paint()..color = secColor;
    final startX = rect.left + math.max(16.0, borderRadius + 2);
    final endX = rect.right - math.max(16.0, borderRadius + 2);
    for (double x = startX; x <= endX; x += 14.0) {
      _drawDiamond(canvas, Offset(x, rect.top + 4.0), 2.5, gold);
      _drawDiamond(canvas, Offset(x, rect.top + 4.0), 1.1, ivory);
      _drawDiamond(canvas, Offset(x, rect.bottom - 4.0), 2.5, gold);
      _drawDiamond(canvas, Offset(x, rect.bottom - 4.0), 1.1, ivory);
    }
    _drawSideRosettes(canvas, rect, metallic, secColor);
  }

  /// Kurdistan: shimmering gold coin hem (kofi coin chain) & royal sash frame
  void _paintKurdishCoin(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    final frame = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.40 : 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.95;
    canvas.drawRRect(_rrect(rect, 3.8), frame);

    final coinFill = Paint()..color = metallic;
    final coinRing = Paint()
      ..color = secColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.85;
    final startX = rect.left + math.max(14.0, borderRadius + 2);
    final endX = rect.right - math.max(14.0, borderRadius + 2);
    for (double x = startX; x <= endX; x += 9.5) {
      canvas.drawCircle(Offset(x, rect.top + 4.2), 1.9, coinFill);
      canvas.drawCircle(Offset(x, rect.top + 4.2), 1.9, coinRing);
      canvas.drawCircle(Offset(x, rect.bottom - 4.2), 1.9, coinFill);
      canvas.drawCircle(Offset(x, rect.bottom - 4.2), 1.9, coinRing);
    }
    _drawSideRosettes(canvas, rect, metallic, secColor);
  }

  /// Bosnia (jelek gold soutache) & Turkey (cepken sirma braid): double gold braid + ornate clasps
  void _paintSoutacheBraid(
    Canvas canvas,
    Rect rect,
    Color accentColor,
    Color secColor,
    Color metallic, {
    required bool tulipClasps,
  }) {
    final innerBraid = Paint()
      ..color = metallic.withValues(alpha: subtle ? 0.42 : 0.72)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.05;
    canvas.drawRRect(_rrect(rect, 4.2), innerBraid);

    final pip = Paint()..color = metallic.withValues(alpha: subtle ? 0.55 : 0.92);
    final startX = rect.left + math.max(16.0, borderRadius + 3);
    final endX = rect.right - math.max(16.0, borderRadius + 3);
    for (double x = startX; x <= endX; x += 11.0) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, rect.top + 4.2), width: 4.5, height: 1.8), const Radius.circular(1)), pip);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, rect.bottom - 4.2), width: 4.5, height: 1.8), const Radius.circular(1)), pip);
    }

    if (tulipClasps) {
      final petal = Paint()..color = metallic;
      final ring = Paint()
        ..color = secColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9;
      for (final cx in [rect.left + 8.5, rect.right - 8.5]) {
        final cy = rect.center.dy;
        _drawDiamond(canvas, Offset(cx, cy), 3.1, petal);
        canvas.drawCircle(Offset(cx, cy - 3.0), 1.2, petal);
        canvas.drawCircle(Offset(cx, cy + 3.0), 1.2, petal);
        canvas.drawCircle(Offset(cx, cy), 1.2, ring);
      }
    } else {
      _drawSideRosettes(canvas, rect, metallic, secColor);
    }
  }

  /// Central Asia (ikat chapan) & Maramures (striped zadii): woven striped selvedge bands + stepped ikat teeth
  void _paintWovenStripes(Canvas canvas, Rect rect, Color accentColor, Color secColor) {
    canvas.save();
    canvas.clipRRect(_rrect(rect, 1.8));
    final bandA = Paint()..color = accentColor.withValues(alpha: subtle ? 0.48 : 0.90);
    final bandB = Paint()..color = secColor.withValues(alpha: subtle ? 0.45 : 0.88);
    canvas.drawRect(Rect.fromLTWH(rect.left + 1.8, rect.top, 4.2, rect.height), bandA);
    canvas.drawRect(Rect.fromLTWH(rect.left + 6.8, rect.top, 2.2, rect.height), bandB);
    canvas.drawRect(Rect.fromLTWH(rect.right - 6.0, rect.top, 4.2, rect.height), bandA);
    canvas.drawRect(Rect.fromLTWH(rect.right - 9.0, rect.top, 2.2, rect.height), bandB);

    for (double y = rect.top + 6; y <= rect.bottom - 6; y += 8.0) {
      _drawDiamond(canvas, Offset(rect.left + 10.6, y), 1.6, bandA);
      _drawDiamond(canvas, Offset(rect.right - 10.6, y), 1.6, bandA);
    }
    canvas.restore();
  }

  /// Folk cross-stitch lozenge border
  void _paintLozengeStitch(Canvas canvas, Rect rect, Color accentColor, Color secColor) {
    final stitchPaint = Paint()..color = accentColor;
    final dotPaint = Paint()..color = secColor;
    final startX = rect.left + math.max(13.0, borderRadius);
    final endX = rect.right - math.max(13.0, borderRadius);
    const step = 11.0;
    for (double x = startX; x <= endX; x += step) {
      _drawDiamond(canvas, Offset(x, rect.top + 3.8), 2.3, stitchPaint);
      _drawDiamond(canvas, Offset(x, rect.bottom - 3.8), 2.3, stitchPaint);
      if (x + step / 2 <= endX) {
        canvas.drawCircle(Offset(x + step / 2, rect.top + 3.8), 1.0, dotPaint);
        canvas.drawCircle(Offset(x + step / 2, rect.bottom - 3.8), 1.0, dotPaint);
      }
    }
  }

  /// The weave of the cloth, faint: the letters stand on it.
  void _paintTexture(Canvas canvas, Rect rect) {
    canvas.save();
    canvas.clipRRect(_rrect(rect, 2));
    final k = theme.background.computeLuminance() > 0.5 ? 0.13 : 0.2;
    Paint thread(Color c, double a) => Paint()..color = c.withValues(alpha: a);
    void columns(double period, void Function(double x) draw) {
      for (double x = rect.left + 12 - period; x < rect.right; x += period) {
        draw(x);
      }
    }

    switch (theme.texture) {
      case 'pleats':
        columns(9, (x) => canvas.drawRect(Rect.fromLTWH(x, rect.top, 1, rect.height), thread(theme.secondary, k)));
      case 'stripes':
        columns(12, (x) => canvas.drawRect(Rect.fromLTWH(x, rect.top, 5, rect.height), thread(theme.accent, k)));
      case 'bands':
        for (double y = rect.top; y < rect.bottom; y += 11) {
          canvas.drawRect(Rect.fromLTWH(rect.left, y, rect.width, 4), thread(theme.secondary, 0.42));
          canvas.drawRect(Rect.fromLTWH(rect.left, y + 5.5, rect.width, 1.6), thread(theme.accent, 0.3));
        }
      case 'check':
        var i = 0;
        columns(8, (x) {
          for (double y = rect.top + (i.isEven ? 0 : 8); y < rect.bottom; y += 16) {
            canvas.drawRect(Rect.fromLTWH(x, y, 8, 8), thread(theme.accent, k * 0.8));
          }
          i++;
        });
      case 'ikat':
        columns(14, (x) {
          for (double y = rect.top - 4; y < rect.bottom; y += 14) {
            canvas.drawPath(
              Path()
                ..moveTo(x + 7, y)
                ..lineTo(x + 12, y + 7)
                ..lineTo(x + 7, y + 14)
                ..lineTo(x + 2, y + 7)
                ..close(),
              thread(theme.secondary, 0.34),
            );
          }
        });
    }
    canvas.restore();
  }

  /// Banat's opreg, Metsovo's apron, the zeybek's oya: a chain of coins above, long fringes below
  void _paintFringe(Canvas canvas, Rect rect, Color accentColor, Color secColor, Color metallic) {
    canvas.drawRRect(
      _rrect(rect, 4.0),
      Paint()
        ..color = metallic.withValues(alpha: subtle ? 0.35 : 0.6)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.9,
    );
    final thread = Paint()
      ..color = accentColor
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round;
    final m = math.max(14.0, borderRadius + 1);
    for (double x = rect.left + m; x <= rect.right - m; x += 4) {
      canvas.drawLine(Offset(x, rect.bottom - 3), Offset(x, rect.bottom - 8.5), thread);
    }
    for (double x = rect.left + m; x <= rect.right - m; x += 10) {
      canvas.drawCircle(Offset(x, rect.top + 4.4), 1.9, Paint()..color = metallic);
      canvas.drawCircle(Offset(x, rect.top + 4.4), 0.8, Paint()..color = secColor);
    }
    _drawSideRosettes(canvas, rect, metallic, secColor);
  }

  /// Oltenia's flowers, Abyaneh's roses, the bindall\u0131's branches
  void _paintRoses(Canvas canvas, Rect rect, Color accentColor, Color secColor) {
    final petal = Paint()..color = accentColor;
    final leaf = Paint()..color = secColor;
    final heart = Paint()..color = theme.background;
    final m = math.max(17.0, borderRadius + 2);
    for (double x = rect.left + m; x <= rect.right - m; x += 16) {
      for (final y in [rect.top + 5.0, rect.bottom - 5.0]) {
        canvas.drawCircle(Offset(x - 5.2, y), 1.2, leaf);
        canvas.drawCircle(Offset(x + 5.2, y), 1.2, leaf);
        for (int i = 0; i < 5; i++) {
          final a = i * 2 * math.pi / 5 - math.pi / 2;
          canvas.drawCircle(Offset(x + math.cos(a) * 1.9, y + math.sin(a) * 1.9), 1.35, petal);
        }
        canvas.drawCircle(Offset(x, y), 0.9, heart);
      }
    }
    _drawSideRosettes(canvas, rect, accentColor, secColor);
  }

  /// The Cyclades: a running wave along both edges
  void _paintWaves(Canvas canvas, Rect rect, Color accentColor, Color secColor) {
    final line = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    final m = math.max(14.0, borderRadius);
    for (final top in [true, false]) {
      final y = top ? rect.top + 7 : rect.bottom - 7;
      final d = top ? -1.0 : 1.0;
      final path = Path();
      for (double x = rect.left + m; x + 12 <= rect.right - m; x += 12) {
        path
          ..moveTo(x, y)
          ..cubicTo(x + 5, y, x + 3.5, y + d * 5, x + 8, y + d * 3.6)
          ..moveTo(x, y)
          ..lineTo(x + 12, y);
      }
      canvas.drawPath(path, line);
    }
    _drawSideRosettes(canvas, rect, accentColor, secColor);
  }

  void _drawSideRosettes(Canvas canvas, Rect rect, Color fillCol, Color ringCol) {
    if (subtle || rect.height < 28) return;
    final dot = Paint()..color = fillCol;
    final ring = Paint()
      ..color = ringCol
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    for (final p in [
      Offset(rect.left + 8.5, rect.center.dy),
      Offset(rect.right - 8.5, rect.center.dy),
    ]) {
      canvas.drawCircle(p, 2.5, dot);
      canvas.drawCircle(p, 3.8, ring);
    }
  }

  void _drawDiamond(Canvas canvas, Offset c, double r, Paint paint) {
    final path = Path()
      ..moveTo(c.dx, c.dy - r)
      ..lineTo(c.dx + r, c.dy)
      ..lineTo(c.dx, c.dy + r)
      ..lineTo(c.dx - r, c.dy)
      ..close();
    canvas.drawPath(path, paint);
  }

  @override
  bool operator ==(Object other) =>
      other is TraditionalButtonBorder &&
      other.theme == theme &&
      other.borderRadius == borderRadius &&
      other.subtle == subtle &&
      other.compact == compact &&
      other.overrideBorderColor == overrideBorderColor &&
      other.side == side;

  @override
  int get hashCode => Object.hash(theme, borderRadius, subtle, compact, overrideBorderColor, side);
}

/// Horizontal woven folk embroidery strip rendered on hub cards & mini-player.
class TraditionalTextileBand extends StatelessWidget {
  final CostumeButtonTheme theme;
  final double height;

  const TraditionalTextileBand({
    super.key,
    required this.theme,
    this.height = 14,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _TraditionalTextileBandPainter(theme),
      ),
    );
  }
}

class _TraditionalTextileBandPainter extends CustomPainter {
  final CostumeButtonTheme theme;
  _TraditionalTextileBandPainter(this.theme);

  @override
  void paint(Canvas canvas, Size size) => paintTextileBand(canvas, size, theme);

  @override
  bool shouldRepaint(covariant _TraditionalTextileBandPainter oldDelegate) => oldDelegate.theme != theme;
}

/// Banda brodată, desenată direct (și în notificarea playerului).
void paintTextileBand(Canvas canvas, Size size, CostumeButtonTheme theme) {
    final bg = Paint()..color = theme.background;
    canvas.drawRect(Offset.zero & size, bg);

    final edge = Paint()..color = theme.border;
    canvas.drawRect(Rect.fromLTWH(0, 0, size.width, 1.5), edge);
    canvas.drawRect(Rect.fromLTWH(0, size.height - 1.5, size.width, 1.5), edge);

    final accent = Paint()..color = theme.accent;
    final sec = Paint()..color = theme.secondary;
    final cy = size.height / 2;
    final ornament = theme.effectiveOrnament;

    if (ornament == 'stripes' || theme.texture == 'bands') {
      for (double x = 0; x < size.width; x += 18) {
        canvas.drawRect(Rect.fromLTWH(x, 1.5, 5, size.height - 3), accent);
        canvas.drawRect(Rect.fromLTWH(x + 7, 1.5, 3, size.height - 3), sec);
      }
      return;
    }

    if (ornament == 'meander') {
      final p = Paint()
        ..color = theme.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      final path = Path();
      for (double x = 4; x + 14 < size.width; x += 14) {
        path.moveTo(x, cy + 3);
        path.lineTo(x, cy - 3);
        path.lineTo(x + 8, cy - 3);
        path.lineTo(x + 8, cy + 3);
        path.lineTo(x + 4, cy + 3);
      }
      canvas.drawPath(path, p);
      return;
    }

    for (double x = 10; x < size.width - 6; x += 14) {
      final r = math.min(3.4, size.height * 0.27);
      final d = Path()
        ..moveTo(x, cy - r)
        ..lineTo(x + r, cy)
        ..lineTo(x, cy + r)
        ..lineTo(x - r, cy)
        ..close();
      canvas.drawPath(d, accent);
      canvas.drawCircle(Offset(x + 7, cy), 1.3, sec);
    }
}

/// Visual miniature traditional costume illustration rendered in Flutter Canvas,
/// matching the exact silhouettes shown in Unified Portal & Ethnic House.
class CostumeMiniFigure extends StatelessWidget {
  final CostumeButtonTheme theme;
  final double width;
  final double height;

  const CostumeMiniFigure({
    super.key,
    required this.theme,
    this.width = 36,
    this.height = 50,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      height: height,
      child: CustomPaint(painter: _CostumeMiniFigurePainter(theme)),
    );
  }
}

class _CostumeMiniFigurePainter extends CustomPainter {
  final CostumeButtonTheme theme;
  _CostumeMiniFigurePainter(this.theme);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100.0, size.height / 144.0);

    final wood = Paint()..color = const Color(0xFF6B4E34);
    final woodLight = Paint()..color = const Color(0xFF8C6949);
    final shirt = Paint()..color = theme.shirtColor;
    final vest = Paint()..color = theme.vestColor;
    final skirt = Paint()..color = theme.skirtColor;
    final sash = Paint()..color = theme.sashColor;
    final trim = Paint()..color = theme.accent;
    final head = Paint()..color = theme.headColor;

    // Wooden display stand
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(28, 134, 44, 6), const Radius.circular(3)), wood);
    canvas.drawRect(const Rect.fromLTWH(47.5, 96, 5, 39), woodLight);

    // Head mannequin & neck
    canvas.drawRect(const Rect.fromLTWH(46, 30, 8, 8), woodLight);
    canvas.drawOval(const Rect.fromLTWH(40, 14, 20, 20), Paint()..color = const Color(0xFFD8BC9B));

    // Headwear
    final h = theme.garmentHead ?? '';
    if (h == 'fez' || h == 'farion') {
      final cap = Path()
        ..moveTo(41, 18)
        ..lineTo(43, 6)
        ..lineTo(57, 6)
        ..lineTo(59, 18)
        ..close();
      canvas.drawPath(cap, head);
      canvas.drawLine(const Offset(56, 7), const Offset(63, 21), Paint()..color = const Color(0xFF1A1414)..strokeWidth = 2);
    } else if (h == 'papakhi' || h == 'kalpak') {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(35, 4, 30, 16), const Radius.circular(6)), head);
    } else if (h == 'doppi' || h == 'zardoppi') {
      final cap = Path()
        ..moveTo(39, 17)
        ..lineTo(43, 8)
        ..lineTo(57, 8)
        ..lineTo(61, 17)
        ..close();
      canvas.drawPath(cap, head);
      canvas.drawCircle(const Offset(46, 13), 1.6, trim);
      canvas.drawCircle(const Offset(54, 13), 1.6, trim);
    } else if (h == 'coincap') {
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(39, 9, 22, 9), const Radius.circular(4)), head);
      for (final x in [42.0, 47.0, 53.0, 58.0]) {
        canvas.drawCircle(Offset(x, 18), 2.0, trim);
      }
    } else if (h == 'sajkaca') {
      final cap = Path()
        ..moveTo(38, 17)
        ..lineTo(42, 8)
        ..lineTo(50, 11)
        ..lineTo(58, 8)
        ..lineTo(62, 17)
        ..close();
      canvas.drawPath(cap, head);
    } else if (h.isNotEmpty) {
      final drape = Path()
        ..moveTo(36, 16)
        ..quadraticBezierTo(50, 3, 64, 16)
        ..lineTo(67, 46)
        ..lineTo(58, 42)
        ..lineTo(58, 19)
        ..lineTo(42, 19)
        ..lineTo(42, 42)
        ..lineTo(33, 46)
        ..close();
      canvas.drawPath(drape, head);
    }

    // Sleeves & shirt torso
    final sleeves = Path()
      ..moveTo(29, 39)
      ..lineTo(71, 39)
      ..lineTo(80, 74)
      ..lineTo(69, 76)
      ..lineTo(64, 52)
      ..lineTo(64, 72)
      ..lineTo(36, 72)
      ..lineTo(36, 52)
      ..lineTo(31, 76)
      ..lineTo(20, 74)
      ..close();
    canvas.drawPath(sleeves, shirt);

    // Lower garment by cut
    if (theme.garmentCut == 'foustanella') {
      final kilt = Path()
        ..moveTo(35, 70)
        ..lineTo(65, 70)
        ..lineTo(77, 108)
        ..lineTo(23, 108)
        ..close();
      canvas.drawPath(kilt, shirt);
      final pleat = Paint()..color = const Color(0xFFD6CFC0)..strokeWidth = 1.6;
      for (double x = 30; x <= 70; x += 6) {
        canvas.drawLine(Offset(50 + (x - 50) * 0.55, 70), Offset(x, 108), pleat);
      }
      canvas.drawRect(const Rect.fromLTWH(38, 108, 8, 22), shirt);
      canvas.drawRect(const Rect.fromLTWH(54, 108, 8, 22), shirt);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(35, 126, 12, 7), const Radius.circular(3)), sash);
      canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(53, 126, 12, 7), const Radius.circular(3)), sash);
    } else if (theme.garmentCut == 'trousers') {
      final leftLeg = Path()
        ..moveTo(34, 70)
        ..quadraticBezierTo(24, 96, 36, 126)
        ..lineTo(48, 126)
        ..lineTo(50, 84)
        ..close();
      final rightLeg = Path()
        ..moveTo(66, 70)
        ..quadraticBezierTo(76, 96, 64, 126)
        ..lineTo(52, 126)
        ..lineTo(50, 84)
        ..close();
      canvas.drawPath(leftLeg, skirt);
      canvas.drawPath(rightLeg, skirt);
    } else if (theme.garmentCut == 'robe') {
      final robe = Path()
        ..moveTo(31, 39)
        ..lineTo(69, 39)
        ..lineTo(74, 126)
        ..lineTo(26, 126)
        ..close();
      canvas.drawPath(robe, vest);
      if (theme.effectiveOrnament == 'stripes') {
        for (double x = 32; x <= 66; x += 8) {
          canvas.drawRect(Rect.fromLTWH(x, 42, 2.5, 82), trim);
        }
      }
      if (theme.effectiveOrnament == 'chokha') {
        for (final x in [36.0, 39.5, 43.0, 54.0, 57.5, 61.0]) {
          canvas.drawRect(Rect.fromLTWH(x, 48, 2.2, 11), trim);
        }
      }
    } else {
      final sk = Path()
        ..moveTo(35, 70)
        ..lineTo(65, 70)
        ..lineTo(75, 126)
        ..lineTo(25, 126)
        ..close();
      canvas.drawPath(sk, skirt);
      canvas.drawRect(const Rect.fromLTWH(27, 119, 46, 4), trim);
      if (theme.garmentApron) {
        const apronRect = Rect.fromLTWH(38, 72, 24, 48);
        canvas.drawRRect(RRect.fromRectAndRadius(apronRect, const Radius.circular(3)), sash);
        if (theme.garmentStyle == 'striped') {
          for (double y = 76; y < 118; y += 7) {
            canvas.drawRect(Rect.fromLTWH(38, y, 24, 2.5), Paint()..color = const Color(0xFF1A1414));
          }
        } else {
          canvas.drawRect(const Rect.fromLTWH(38, 112, 24, 3.5), trim);
        }
      }
    }

    if (theme.garmentCut != 'robe') {
      final vLeft = Path()
        ..moveTo(35, 39)
        ..lineTo(48, 39)
        ..lineTo(47, 68)
        ..lineTo(35, 68)
        ..close();
      final vRight = Path()
        ..moveTo(52, 39)
        ..lineTo(65, 39)
        ..lineTo(65, 68)
        ..lineTo(53, 68)
        ..close();
      canvas.drawPath(vLeft, vest);
      canvas.drawPath(vRight, vest);
      final trimStroke = Paint()
        ..color = theme.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8;
      canvas.drawPath(vLeft, trimStroke);
      canvas.drawPath(vRight, trimStroke);
    }

    // Woven waist sash
    canvas.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTWH(33, 66, 34, 8), const Radius.circular(3)), sash);
    canvas.drawRect(const Rect.fromLTWH(34, 69, 32, 2), trim);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CostumeMiniFigurePainter oldDelegate) => oldDelegate.theme != theme;
}

/// Read-only banner showing the active country's synced traditional costume
/// visually (miniature costume figure + Native & English names) with a manual
/// refresh button. Changing costumes happens in Unified Portal or Ethnic House.
class TraditionalCostumeBanner extends StatelessWidget {
  final CostumeButtonTheme theme;
  final String countryLabel;
  final VoidCallback? onRefresh;
  final bool syncing;

  const TraditionalCostumeBanner({
    super.key,
    required this.theme,
    required this.countryLabel,
    this.onRefresh,
    this.syncing = false,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 800),
        decoration: ShapeDecoration(
          color: theme.background.withValues(alpha: 0.94),
          shape: TraditionalButtonBorder(theme: theme, borderRadius: 16),
          shadows: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.28),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 58,
              decoration: BoxDecoration(
                color: (theme.background.computeLuminance() > 0.5 ? Colors.black : Colors.white).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.border.withValues(alpha: 0.7), width: 1.2),
              ),
              padding: const EdgeInsets.all(2),
              child: CostumeMiniFigure(theme: theme, width: 38, height: 52),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${countryLabel.toUpperCase()} \u00b7 ${theme.ornamentLabel.toUpperCase()}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.foreground.withValues(alpha: 0.72),
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    theme.nativeName.isNotEmpty ? theme.nativeName : theme.costumeName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.foreground,
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (theme.costumeName.isNotEmpty &&
                      theme.costumeName.toLowerCase() != theme.nativeName.toLowerCase())
                    Text(
                      theme.costumeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: theme.foreground.withValues(alpha: 0.84),
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  const SizedBox(height: 2),
                  Text(
                    'Synced from Unified Portal & Ethnic House (read-only here)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: theme.foreground.withValues(alpha: 0.62),
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            if (onRefresh != null) ...[
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'Sincronizeaz\u0103 costumul din Portal',
                onPressed: syncing ? null : onRefresh,
                icon: syncing
                    ? SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: theme.iconForeground,
                        ),
                      )
                    : const Icon(Icons.sync, size: 20),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Costum pentru o țară fără costum în portal: culorile temei ei și un ornament
/// ales după codul țării (mereu același). [CostumeButtonTheme.costumeId] e gol.
CostumeButtonTheme costumeFromCountryTheme(CountryTheme t) {
  final dark = Color.alphaBlend(t.accentColor.withValues(alpha: 0.30), const Color(0xFF17120F));
  final light = Color.lerp(t.accentColor, Colors.white, 0.55)!;
  const motifs = ['tree', 'star', 'lozenge'];
  final code = t.id.split('_').last;
  return CostumeButtonTheme(
    country: code,
    costumeId: '',
    costumeName: '',
    nativeName: '',
    background: dark,
    foreground: const Color(0xFFFFFBF2),
    accent: light,
    accentForeground: const Color(0xFF1B1410),
    secondary: t.accentColor,
    border: light,
    pattern: 'stitch',
    motif: motifs[code.codeUnits.fold<int>(0, (a, b) => a + b) % motifs.length],
  );
}

/// Singleton read-only store keeping MusicSync's button themes synchronized
/// with the traditional costumes chosen in Unified Portal & Ethnic House.
class CostumeThemeStore extends ChangeNotifier {
  CostumeThemeStore._();
  static final CostumeThemeStore instance = CostumeThemeStore._();

  final Map<String, CostumeButtonTheme> _themes = Map<String, CostumeButtonTheme>.from(kDefaultCostumeButtonThemes);
  bool _loaded = false;
  bool _syncing = false;
  DateTime? _lastSync;

  Map<String, CostumeButtonTheme> get all => Map.unmodifiable(_themes);
  DateTime? get lastSync => _lastSync;
  bool get syncing => _syncing;

  /// Resolves the synced traditional costume theme for a MusicSync theme ID
  /// (e.g. 'bosnia', 'grecia', 'turcia', 'central asia') or display name.
  CostumeButtonTheme? forTheme(String themeId, {String? themeName}) {
    final cid = normalizePortalCountryId(themeId) ?? normalizePortalCountryId(themeName);
    if (cid == null) {
      // o țară adăugată de utilizator (sau o temă comună): fără costum în
      // portal, butoanele ei se brodează din propriile culori
      final own = appThemes[themeId];
      return own == null ? null : costumeFromCountryTheme(own);
    }
    return _themes[cid] ?? kDefaultCostumeButtonThemes[cid];
  }

  Future<void> init() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_kCostumeThemesPrefsKey);
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          decoded.forEach((k, v) {
            if (v is Map) {
              final item = CostumeButtonTheme.fromJson(Map<String, dynamic>.from(v));
              if (item.country.isNotEmpty) _themes[item.country] = item;
            }
          });
          notifyListeners();
        }
      }
    } catch (e) {
      debugPrint('[CostumeThemeStore] load cache failed: $e');
    }
  }

  /// Read-only GET sync from Unified Portal (/api/hub/costumes).
  /// Safe to call anytime; silently keeps cached/default themes when offline.
  Future<bool> sync({bool force = false}) async {
    if (_syncing) return false;
    if (!force && _lastSync != null && DateTime.now().difference(_lastSync!) < const Duration(seconds: 20)) {
      return false;
    }
    _syncing = true;
    notifyListeners();
    try {
      final payload = await EthnicSync.fetchCostumeThemes();
      if (payload == null) return false;
      final countries = payload['countries'];
      if (countries is! List) return false;

      bool changed = false;
      for (final raw in countries) {
        if (raw is! Map) continue;
        final parsed = CostumeButtonTheme.fromApiCountry(Map<String, dynamic>.from(raw));
        if (parsed.country.isEmpty) continue;
        if (_themes[parsed.country] != parsed) {
          _themes[parsed.country] = parsed;
          changed = true;
        }
      }
      _lastSync = DateTime.now();
      if (changed) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final map = {for (final e in _themes.entries) e.key: e.value.toJson()};
          await prefs.setString(_kCostumeThemesPrefsKey, jsonEncode(map));
        } catch (e) {
          debugPrint('[CostumeThemeStore] save cache failed: $e');
        }
      }
      return true;
    } catch (e) {
      debugPrint('[CostumeThemeStore] sync failed: $e');
      return false;
    } finally {
      _syncing = false;
      notifyListeners();
    }
  }

  @visibleForTesting
  void applyForTest(CostumeButtonTheme theme) {
    _themes[theme.country] = theme;
    notifyListeners();
  }
}
