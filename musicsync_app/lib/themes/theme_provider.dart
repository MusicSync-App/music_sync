import 'dart:async' show unawaited;
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../remote/shared_themes.dart';
import 'app_themes.dart';
import 'costume_button_theme.dart';
import 'country_detector.dart' show kDefaultThemeId;
import 'theme_photos.dart';
import 'user_themes.dart';

const String _kAutoThemePrefsKey = 'auto_theme_enabled';

class ThemeProvider extends ChangeNotifier {
  CountryTheme _currentTheme = appThemes['grecia']!;
  ThemePhoto? _currentBackground; // Poza de fundal curent?
  bool _autoThemeEnabled = true;
  bool _disposed = false;

  CountryTheme get currentTheme => _currentTheme;
  ThemePhoto? get currentBackground => _currentBackground;

  /// Costumul tradi?ional activ pentru ?ara curent? (sincronizat read-only din
  /// Unified Portal ?i Ethnic House).
  CostumeButtonTheme? get currentCostumeTheme =>
      CostumeThemeStore.instance.forTheme(_currentTheme.id, themeName: _currentTheme.name);

  /// Tema se schimb? singur? dup? ?ara playlistului / postului de radio
  /// pornit (Grecia dac? nu se poate detecta).
  bool get autoThemeEnabled => _autoThemeEnabled;

  ThemeProvider() {
    // Selecteaz? o imagine random pentru tema ini?ial? (Grecia) la pornirea aplica?iei
    _pickRandomImage();
    _loadAutoThemePref();
    UserThemes.instance.addListener(_onUserThemesChanged);
    SharedThemes.instance.addListener(_onUserThemesChanged); // teme comune sincronizate
    CostumeThemeStore.instance.addListener(_onCostumesChanged); // costume tradi?ionale din Portal
  }

  void _onCostumesChanged() {
    notifyListeners();
  }

  /// O ?ar? ad?ugat? (sau comun?) a fost ?tears? / modificat? ? dac? era
  /// activ?, revenim la Grecia / reconstruim tema cu culorile noi. Pozele
  /// comune noi ale temei active pot deveni fundal.
  void _onUserThemesChanged() {
    final latest = appThemes[_currentTheme.id];
    if (latest == null) {
      switchTheme(kDefaultThemeId);
    } else if (!identical(latest, _currentTheme)) {
      _currentTheme = latest;
      _pickRandomImage();
      notifyListeners();
    } else if (_currentBackground == null || !ThemePhotos.instance.photosFor(_currentTheme).contains(_currentBackground)) {
      _pickRandomImage();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    UserThemes.instance.removeListener(_onUserThemesChanged);
    SharedThemes.instance.removeListener(_onUserThemesChanged);
    CostumeThemeStore.instance.removeListener(_onCostumesChanged);
    super.dispose();
  }

  Future<void> _loadAutoThemePref() async {
    final prefs = await SharedPreferences.getInstance();
    if (_disposed) return;
    _autoThemeEnabled = prefs.getBool(_kAutoThemePrefsKey) ?? true;
    notifyListeners();
  }

  Future<void> setAutoThemeEnabled(bool enabled) async {
    _autoThemeEnabled = enabled;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kAutoThemePrefsKey, enabled);
  }

  /// Aplic? tema detectat? automat (doar dac? op?iunea e activ?).
  void applyAutoTheme(String themeId) {
    if (!_autoThemeEnabled || themeId == _currentTheme.id) return;
    switchTheme(themeId);
  }

  // Func?ie intern? care alege o imagine la ?nt?mplare din pozele temei curente
  void _pickRandomImage() {
    final photos = ThemePhotos.instance.photosFor(_currentTheme);
    _currentBackground = photos.isEmpty ? null : photos[Random().nextInt(photos.length)];
  }

  // Transform? tema ??rii curente ?n ThemeData pentru MaterialApp,
  // ?mbr?c?nd toate butoanele aplica?iei ?n costumul tradi?ional sincronizat
  // din Unified Portal & Ethnic House.
  ThemeData get themeData {
    // Dialogurile/meniurile/cardurile M3 folosesc surfaceContainer*, pe care
    // fromSeed(brightness: dark) le face mereu ?nchise ? dar textul temei
    // Grecia e ?nchis la culoare, deci textul (ex. linkul lipit ?n dialogul
    // de playlist) ajungea ?nchis pe ?nchis. Le leg?m de cardBackground-ul
    // temei, cu text ales dup? luminozitatea lui.
    final surface = _currentTheme.cardBackground;
    final onSurface = surface.computeLuminance() > 0.5 ? const Color(0xFF1A1A1A) : Colors.white;
    final costume = currentCostumeTheme;

    return ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: _currentTheme.scaffoldBackground,
      primaryColor: _currentTheme.accentColor,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _currentTheme.accentColor,
        primary: _currentTheme.accentColor,
        secondary: costume?.accent ?? _currentTheme.accentColor,
        surface: surface,
        onSurface: onSurface,
        onSurfaceVariant: onSurface.withValues(alpha: 0.7),
        surfaceContainerLowest: surface,
        surfaceContainerLow: surface,
        surfaceContainer: surface,
        surfaceContainerHigh: surface,
        surfaceContainerHighest: surface,
        brightness: Brightness.dark,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: _currentTheme.scaffoldBackground,
        foregroundColor: _currentTheme.textColor,
      ),
      // Pe suprafe?e (carduri, dialoguri, c?mpuri) textul trebuie s?
      // contrasteze cu cardBackground, nu cu fundalul ecranului.
      textTheme: TextTheme(
        bodyLarge: TextStyle(color: onSurface),
        bodyMedium: TextStyle(color: onSurface),
      ),
      elevatedButtonTheme: costume == null
          ? null
          : ElevatedButtonThemeData(
              style: ElevatedButton.styleFrom(
                backgroundColor: costume.background,
                foregroundColor: costume.foreground,
                disabledBackgroundColor: costume.background.withValues(alpha: 0.45),
                disabledForegroundColor: costume.foreground.withValues(alpha: 0.55),
                textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.2),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                elevation: 3,
                shape: TraditionalButtonBorder(theme: costume, borderRadius: 13),
              ),
            ),
      filledButtonTheme: costume == null
          ? null
          : FilledButtonThemeData(
              style: FilledButton.styleFrom(
                backgroundColor: costume.background,
                foregroundColor: costume.foreground,
                disabledBackgroundColor: costume.background.withValues(alpha: 0.45),
                disabledForegroundColor: costume.foreground.withValues(alpha: 0.55),
                textStyle: const TextStyle(fontWeight: FontWeight.w700, letterSpacing: 0.2),
                padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 14),
                shape: TraditionalButtonBorder(theme: costume, borderRadius: 13),
              ),
            ),
      outlinedButtonTheme: costume == null
          ? null
          : OutlinedButtonThemeData(
              style: OutlinedButton.styleFrom(
                backgroundColor: costume.background.withValues(alpha: 0.22),
                foregroundColor: onSurface,
                textStyle: const TextStyle(fontWeight: FontWeight.w600),
                padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 13),
                side: BorderSide.none,
                shape: TraditionalButtonBorder(theme: costume, borderRadius: 13, subtle: true),
              ),
            ),
      textButtonTheme: costume == null
          ? null
          : TextButtonThemeData(
              style: TextButton.styleFrom(
                backgroundColor: costume.background.withValues(alpha: 0.16),
                foregroundColor: onSurface,
                textStyle: const TextStyle(fontWeight: FontWeight.w600),
                padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 10),
                shape: TraditionalButtonBorder(theme: costume, borderRadius: 11, subtle: true),
              ),
            ),
      iconButtonTheme: costume == null
          ? null
          : IconButtonThemeData(
              style: IconButton.styleFrom(
                backgroundColor: costume.iconFill.withValues(alpha: 0.90),
                foregroundColor: costume.iconForeground,
                disabledBackgroundColor: costume.iconFill.withValues(alpha: 0.35),
                disabledForegroundColor: costume.iconForeground.withValues(alpha: 0.45),
                shape: TraditionalButtonBorder(
                  theme: costume,
                  borderRadius: 14,
                  compact: true,
                  overrideBorderColor: costume.iconBorder,
                ),
              ),
            ),
      floatingActionButtonTheme: costume == null
          ? null
          : FloatingActionButtonThemeData(
              backgroundColor: costume.background,
              foregroundColor: costume.foreground,
              elevation: 4,
              shape: TraditionalButtonBorder(theme: costume, borderRadius: 16, compact: true),
            ),
      popupMenuTheme: costume == null
          ? null
          : PopupMenuThemeData(
              color: surface,
              shape: TraditionalButtonBorder(theme: costume, borderRadius: 14, subtle: true),
            ),
      segmentedButtonTheme: costume == null
          ? null
          : SegmentedButtonThemeData(
              style: ButtonStyle(
                backgroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) return costume.background;
                  return costume.background.withValues(alpha: 0.16);
                }),
                foregroundColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) return costume.foreground;
                  return onSurface;
                }),
                side: WidgetStatePropertyAll(BorderSide(color: costume.border.withValues(alpha: 0.85), width: 1.4)),
                shape: WidgetStatePropertyAll(TraditionalButtonBorder(theme: costume, borderRadius: 10, subtle: true)),
              ),
            ),
      chipTheme: costume == null
          ? null
          : ChipThemeData(
              backgroundColor: costume.background.withValues(alpha: 0.2),
              selectedColor: costume.background,
              labelStyle: TextStyle(color: onSurface),
              secondaryLabelStyle: TextStyle(color: costume.foreground, fontWeight: FontWeight.w600),
              checkmarkColor: costume.accent,
              side: BorderSide(color: costume.border.withValues(alpha: 0.8), width: 1.3),
              shape: TraditionalButtonBorder(theme: costume, borderRadius: 10, subtle: true),
            ),
    );
  }

  void switchTheme(String themeId) {
    if (appThemes.containsKey(themeId)) {
      _currentTheme = appThemes[themeId]!;
      _pickRandomImage(); // Alege o nou? imagine random c?nd utilizatorul schimb? ?ara
      notifyListeners();
      unawaited(CostumeThemeStore.instance.sync());
    }
  }
}
