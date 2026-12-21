import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../remote/ethnic_sync.dart';

const String _kCostumeThemesPrefsKey = 'portal_costume_themes_v1';

/// Maps a MusicSync theme ID or display name (Romanian or English, with or
/// without diacritics) to the canonical country ID used by Unified Portal &
/// Ethnic House. Returns null for countries that don't have a portal costume.
String? normalizePortalCountryId(String? raw) {
  if (raw == null) return null;
  var s = raw.trim().toLowerCase();
  if (s.isEmpty) return null;
  const folds = {
    '\u0103': 'a', '\u00e2': 'a', '\u00ee': 'i', '\u0219': 's', '\u015f': 's',
    '\u021b': 't', '\u0163': 't', '\u00e9': 'e', '\u00e8': 'e', '\u00e1': 'a',
    '\u00ed': 'i', '\u00f3': 'o', '\u00fa': 'u', '\u00fc': 'u', '\u00f6': 'o',
    '\u00e7': 'c', '\u011f': 'g', '\u0131': 'i', '\u0161': 's', '\u010d': 'c',
    '\u0107': 'c', '\u017e': 'z', '\u0111': 'd',
  };
  folds.forEach((k, v) => s = s.replaceAll(k, v));
  s = s.replaceAll(RegExp(r'[^a-z0-9]+'), ' ').trim();

  if (s.contains('armeni')) return 'armenia';
  if (s.contains('azerb')) return 'azerbaijan';
  if (s.contains('bosni')) return 'bosnia';
  if (s.contains('central asia') || s.contains('asia central') || s == 'central_asia') {
    return 'central_asia';
  }
  if (s.contains('georgi') || s.contains('gruzi')) return 'georgia';
  if (s.contains('greci') || s.contains('greec') || s.contains('elada')) return 'greece';
  if (s == 'iran' || s.contains('persi')) return 'iran';
  if (s.contains('kurd')) return 'kurdistan';
  if (s.contains('romani')) return 'romania';
  if (s.contains('serbi') || s.contains('sarbi')) return 'serbia';
  if (s.contains('turci') || s.contains('turke') || s.contains('turkiy')) return 'turkey';
  return null;
}

Color _parseHexColor(String? raw, Color fallback) {
  if (raw == null) return fallback;
  final m = RegExp(r'^#?([0-9a-fA-F]{6})$').firstMatch(raw.trim());
  if (m == null) return fallback;
  return Color(int.parse('FF${m.group(1)!}', radix: 16));
}

String _toHexColor(Color c) {
  final rgb = c.toARGB32() & 0x00FFFFFF;
  return '#${rgb.toRadixString(16).padLeft(6, '0').toUpperCase()}';
}

/// Traditional costume button theme synced read-only from Unified Portal &
/// Ethnic House. MusicSync never mutates costume selections.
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
  final String motif; // 'lozenge' | 'star' | 'tree'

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
    required this.motif,
  });

  String get displayLabel {
    if (nativeName.isEmpty) return costumeName;
    if (costumeName.isEmpty || nativeName.toLowerCase() == costumeName.toLowerCase()) {
      return nativeName;
    }
    return '$nativeName · $costumeName';
  }

  /// Background suitable for icon buttons where icons may expect a dark/rich fill.
  Color get iconFill => background.computeLuminance() > 0.5 ? accent : background;
  Color get iconForeground => background.computeLuminance() > 0.5 ? accentForeground : foreground;
  Color get iconBorder => background.computeLuminance() > 0.5 ? background : border;

  factory CostumeButtonTheme.fromApiCountry(Map<String, dynamic> entry) {
    final country = '${entry['country'] ?? ''}'.trim();
    final sel = entry['selected'] is Map
        ? Map<String, dynamic>.from(entry['selected'] as Map)
        : const <String, dynamic>{};
    final bt = sel['buttonTheme'] is Map
        ? Map<String, dynamic>.from(sel['buttonTheme'] as Map)
        : const <String, dynamic>{};
    final fallback = kDefaultCostumeButtonThemes[country];
    return CostumeButtonTheme(
      country: country,
      costumeId: '${entry['selectedId'] ?? sel['id'] ?? fallback?.costumeId ?? ''}',
      costumeName: '${sel['name'] ?? fallback?.costumeName ?? 'Traditional costume'}',
      nativeName: '${sel['nativeName'] ?? sel['name'] ?? fallback?.nativeName ?? ''}',
      background: _parseHexColor(bt['background'] as String?, fallback?.background ?? const Color(0xFF2B1E1A)),
      foreground: _parseHexColor(bt['foreground'] as String?, fallback?.foreground ?? const Color(0xFFFFFBF2)),
      accent: _parseHexColor(bt['accent'] as String?, fallback?.accent ?? const Color(0xFFC9A13B)),
      accentForeground: _parseHexColor(bt['accentForeground'] as String?, fallback?.accentForeground ?? const Color(0xFFFFFBF2)),
      secondary: _parseHexColor(bt['secondary'] as String?, fallback?.secondary ?? const Color(0xFF8F241C)),
      border: _parseHexColor(bt['border'] as String?, fallback?.border ?? const Color(0xFFC9A13B)),
      pattern: '${bt['pattern'] ?? fallback?.pattern ?? 'stitch'}',
      motif: '${bt['motif'] ?? fallback?.motif ?? 'lozenge'}',
    );
  }

  factory CostumeButtonTheme.fromJson(Map<String, dynamic> m) {
    final country = '${m['country'] ?? ''}'.trim();
    final fallback = kDefaultCostumeButtonThemes[country];
    return CostumeButtonTheme(
      country: country,
      costumeId: '${m['costumeId'] ?? fallback?.costumeId ?? ''}',
      costumeName: '${m['costumeName'] ?? fallback?.costumeName ?? 'Traditional costume'}',
      nativeName: '${m['nativeName'] ?? fallback?.nativeName ?? ''}',
      background: _parseHexColor(m['background'] as String?, fallback?.background ?? const Color(0xFF2B1E1A)),
      foreground: _parseHexColor(m['foreground'] as String?, fallback?.foreground ?? const Color(0xFFFFFBF2)),
      accent: _parseHexColor(m['accent'] as String?, fallback?.accent ?? const Color(0xFFC9A13B)),
      accentForeground: _parseHexColor(m['accentForeground'] as String?, fallback?.accentForeground ?? const Color(0xFFFFFBF2)),
      secondary: _parseHexColor(m['secondary'] as String?, fallback?.secondary ?? const Color(0xFF8F241C)),
      border: _parseHexColor(m['border'] as String?, fallback?.border ?? const Color(0xFFC9A13B)),
      pattern: '${m['pattern'] ?? fallback?.pattern ?? 'stitch'}',
      motif: '${m['motif'] ?? fallback?.motif ?? 'lozenge'}',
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
      };

  @override
  bool operator ==(Object other) =>
      other is CostumeButtonTheme &&
      other.country == country &&
      other.costumeId == costumeId &&
      other.background == background &&
      other.foreground == foreground &&
      other.accent == accent &&
      other.secondary == secondary &&
      other.border == border &&
      other.pattern == pattern &&
      other.motif == motif;

  @override
  int get hashCode => Object.hash(country, costumeId, background, foreground, accent, secondary, border, pattern, motif);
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
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFFE8D8B0),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'azerbaijan': CostumeButtonTheme(
    country: 'azerbaijan',
    costumeId: 'arxaliq',
    costumeName: 'Arkhalig and kalaghayi',
    nativeName: 'Arxal\u0131q v\u0259 k\u0259la\u011fay\u0131',
    background: Color(0xFF5A1E3A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF2A2A5A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'bosnia': CostumeButtonTheme(
    country: 'bosnia',
    costumeId: 'dimije-jelek',
    costumeName: 'Dimije and jelek',
    nativeName: 'Dimije, jelek i fes',
    background: Color(0xFF5A1A2A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF7A3A5A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'central_asia': CostumeButtonTheme(
    country: 'central_asia',
    costumeId: 'chopon-doppi',
    costumeName: 'Chapan and doppi',
    nativeName: "Chopon va do'ppi",
    background: Color(0xFF2A3A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC8202A),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFFD4A020),
    border: Color(0xFFC8202A),
    pattern: 'stripes',
    motif: 'lozenge',
  ),
  'georgia': CostumeButtonTheme(
    country: 'georgia',
    costumeId: 'chokha-costume',
    costumeName: 'Chokha',
    nativeName: '\u10e9\u10dd\u10ee\u10d0',
    background: Color(0xFF1E1A1A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFF5A5650),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF2A2624),
    border: Color(0xFF5A5650),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'greece': CostumeButtonTheme(
    country: 'greece',
    costumeId: 'foustanella',
    costumeName: 'Foustanella',
    nativeName: '\u03a6\u03bf\u03c5\u03c3\u03c4\u03b1\u03bd\u03ad\u03bb\u03b1',
    background: Color(0xFF1E2A55),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFB3202A),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFFF4F0E6),
    border: Color(0xFFB3202A),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'iran': CostumeButtonTheme(
    country: 'iran',
    costumeId: 'qashqai-dress',
    costumeName: 'Qashqai festive dress',
    nativeName: '\u0644\u0628\u0627\u0633 \u0642\u0634\u0642\u0627\u06cc\u06cc',
    background: Color(0xFF2A4A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC8202A),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFFC8202A),
    border: Color(0xFFC8202A),
    pattern: 'braid',
    motif: 'lozenge',
  ),
  'kurdistan': CostumeButtonTheme(
    country: 'kurdistan',
    costumeId: 'kiras-fistan',
    costumeName: 'Kiras and fistan',
    nativeName: 'Kiras \u00fb fistan',
    background: Color(0xFF5A2A8A),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFFC8A03A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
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
  ),
  'turkey': CostumeButtonTheme(
    country: 'turkey',
    costumeId: 'salvar-cepken',
    costumeName: '\u015ealvar and cepken',
    nativeName: '\u015ealvar ve cepken',
    background: Color(0xFF7A1E22),
    foreground: Color(0xFFFFFBF2),
    accent: Color(0xFFC9A13B),
    accentForeground: Color(0xFFFFFBF2),
    secondary: Color(0xFF3A2A4A),
    border: Color(0xFFC9A13B),
    pattern: 'braid',
    motif: 'lozenge',
  ),
};

/// Custom Material OutlinedBorder that paints the selected traditional
/// costume's embroidery motif (metallic braid, folk cross-stitch, or woven
/// ikat stripes) onto every button in MusicSync.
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
  EdgeInsetsGeometry get dimensions => EdgeInsets.all(subtle ? 1.2 : 1.8);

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
  Path getInnerPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect, subtle ? 1.2 : 1.8));

  @override
  Path getOuterPath(Rect rect, {TextDirection? textDirection}) => Path()..addRRect(_rrect(rect));

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    if (rect.width <= 4 || rect.height <= 4) return;
    final alpha = subtle ? 0.72 : 0.96;
    final outerColor = _primaryBorder.withValues(alpha: alpha);
    final accentColor = theme.accent.withValues(alpha: subtle ? 0.65 : 0.92);
    final secColor = theme.secondary.withValues(alpha: subtle ? 0.55 : 0.88);

    // 1. Outer traditional border frame
    final outerPaint = Paint()
      ..color = outerColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = subtle ? 1.3 : 1.9;
    canvas.drawRRect(_rrect(rect, outerPaint.strokeWidth / 2), outerPaint);

    // 2. Pattern-specific embroidery trim
    if (theme.pattern == 'braid') {
      final innerPaint = Paint()
        ..color = accentColor.withValues(alpha: subtle ? 0.35 : 0.55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.85;
      if (rect.width > 24 && rect.height > 20) {
        canvas.drawRRect(_rrect(rect, 3.6), innerPaint);
      }
      if (!subtle && rect.width >= 56 && rect.height >= 28) {
        final dotPaint = Paint()..color = accentColor;
        final ringPaint = Paint()
          ..color = secColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.9;
        for (final p in [
          Offset(rect.left + 7.5, rect.center.dy),
          Offset(rect.right - 7.5, rect.center.dy),
        ]) {
          canvas.drawCircle(p, 2.2, dotPaint);
          canvas.drawCircle(p, 3.3, ringPaint);
        }
      }
      return;
    }

    if (theme.pattern == 'stripes') {
      if (!compact && rect.width >= 52 && rect.height >= 24) {
        canvas.save();
        canvas.clipRRect(_rrect(rect, 1.4));
        final bandA = Paint()..color = accentColor.withValues(alpha: subtle ? 0.45 : 0.85);
        final bandB = Paint()..color = secColor.withValues(alpha: subtle ? 0.45 : 0.85);
        canvas.drawRect(Rect.fromLTWH(rect.left + 1.5, rect.top, 3.2, rect.height), bandA);
        canvas.drawRect(Rect.fromLTWH(rect.left + 5.2, rect.top, 1.8, rect.height), bandB);
        canvas.drawRect(Rect.fromLTWH(rect.right - 4.7, rect.top, 3.2, rect.height), bandA);
        canvas.drawRect(Rect.fromLTWH(rect.right - 7.0, rect.top, 1.8, rect.height), bandB);
        canvas.restore();
      } else {
        final ring = Paint()
          ..color = secColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0;
        canvas.drawRRect(_rrect(rect, 3.4), ring);
      }
      return;
    }

    // Default: 'stitch' (cross-stitch lozenge / star / tree folk diamonds along top & bottom edges)
    final stitchPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.fill;
    final dotPaint = Paint()
      ..color = secColor
      ..style = PaintingStyle.fill;

    if (!compact && rect.width >= 64 && rect.height >= 26) {
      final startX = rect.left + math.max(12.0, borderRadius);
      final endX = rect.right - math.max(12.0, borderRadius);
      const step = 11.0;
      for (double x = startX; x <= endX; x += step) {
        _drawDiamond(canvas, Offset(x, rect.top + 3.2), 2.1, stitchPaint);
        _drawDiamond(canvas, Offset(x, rect.bottom - 3.2), 2.1, stitchPaint);
        if (x + step / 2 <= endX) {
          canvas.drawCircle(Offset(x + step / 2, rect.top + 3.2), 0.9, dotPaint);
          canvas.drawCircle(Offset(x + step / 2, rect.bottom - 3.2), 0.9, dotPaint);
        }
      }
    } else if (rect.width >= 26 && rect.height >= 26) {
      _drawDiamond(canvas, Offset(rect.center.dx, rect.top + 3.0), 1.8, stitchPaint);
      _drawDiamond(canvas, Offset(rect.center.dx, rect.bottom - 3.0), 1.8, stitchPaint);
      _drawDiamond(canvas, Offset(rect.left + 3.0, rect.center.dy), 1.8, stitchPaint);
      _drawDiamond(canvas, Offset(rect.right - 3.0, rect.center.dy), 1.8, stitchPaint);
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

  /// Resolves the synced traditional costume theme for a MusicSync theme ID
  /// (e.g. 'bosnia', 'grecia', 'turcia', 'central asia') or display name.
  CostumeButtonTheme? forTheme(String themeId, {String? themeName}) {
    final cid = normalizePortalCountryId(themeId) ?? normalizePortalCountryId(themeName);
    if (cid == null) return null;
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
        notifyListeners();
      }
      return true;
    } catch (e) {
      debugPrint('[CostumeThemeStore] sync failed: $e');
      return false;
    } finally {
      _syncing = false;
    }
  }

  @visibleForTesting
  void applyForTest(CostumeButtonTheme theme) {
    _themes[theme.country] = theme;
    notifyListeners();
  }
}
