import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsync_app/themes/costume_button_theme.dart';
import 'package:musicsync_app/themes/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('normalizePortalCountryId maps all MusicSync theme IDs and Romanian names', () {
    expect(normalizePortalCountryId('bosnia'), 'bosnia');
    expect(normalizePortalCountryId('grecia'), 'greece');
    expect(normalizePortalCountryId('turcia'), 'turkey');
    expect(normalizePortalCountryId('azerbaidjan'), 'azerbaijan');
    expect(normalizePortalCountryId('central asia'), 'central_asia');
    expect(normalizePortalCountryId('Asia Central\u0103'), 'central_asia');
    expect(normalizePortalCountryId('Rom\u00e2nia'), 'romania');
    expect(normalizePortalCountryId('S\u00e2rbia'), 'serbia');
    expect(normalizePortalCountryId('Georgia'), 'georgia');
    expect(normalizePortalCountryId('armenia'), 'armenia');
    expect(normalizePortalCountryId('iran'), 'iran');
    expect(normalizePortalCountryId('kurdistan'), 'kurdistan');
    expect(normalizePortalCountryId('unknown-place'), isNull);
  });

  test('CostumeButtonTheme parses Unified Portal /api/hub/costumes payload including garment and colors', () {
    final parsed = CostumeButtonTheme.fromApiCountry({
      'country': 'bosnia',
      'selectedId': 'fermen-costume',
      'selected': {
        'id': 'fermen-costume',
        'name': 'Fermen and \u0161areni pojas',
        'nativeName': 'Fermen i \u0161areni pojas',
        'colors': {
          'shirt': '#F6F0E4',
          'vest': '#1A2A4A',
          'skirt': '#30202A',
          'sash': '#9A2424',
          'head': '#8E1B22',
        },
        'garment': {
          'cut': 'trousers',
          'head': 'fez',
          'apron': false,
          'style': null,
        },
        'buttonTheme': {
          'background': '#1A2A4A',
          'foreground': '#FFFBF2',
          'accent': '#D4A843',
          'accentForeground': '#1B1410',
          'secondary': '#9A2424',
          'border': '#D4A843',
          'pattern': 'braid',
          'motif': 'lozenge',
        },
      },
    });
    expect(parsed.country, 'bosnia');
    expect(parsed.costumeId, 'fermen-costume');
    expect(parsed.displayLabel, 'Fermen i \u0161areni pojas \u00b7 Fermen and \u0161areni pojas');
    expect(parsed.background, const Color(0xFF1A2A4A));
    expect(parsed.border, const Color(0xFFD4A843));
    expect(parsed.garmentCut, 'trousers');
    expect(parsed.garmentHead, 'fez');
    expect(parsed.garmentApron, isFalse);
    expect(parsed.effectiveOrnament, 'bosnia_braid');

    final roundTrip = CostumeButtonTheme.fromJson(parsed.toJson());
    expect(roundTrip, parsed);
  });

  test('All 11 default countries resolve distinct traditional ornaments and garment silhouettes', () {
    expect(kDefaultCostumeButtonThemes.length, 11);
    expect(kDefaultCostumeButtonThemes['greece']!.effectiveOrnament, 'meander');
    expect(kDefaultCostumeButtonThemes['romania']!.effectiveOrnament, 'tree');
    expect(kDefaultCostumeButtonThemes['serbia']!.effectiveOrnament, 'star');
    expect(kDefaultCostumeButtonThemes['georgia']!.effectiveOrnament, 'chokha');
    expect(kDefaultCostumeButtonThemes['azerbaijan']!.effectiveOrnament, 'buta');
    expect(kDefaultCostumeButtonThemes['iran']!.effectiveOrnament, 'buta');
    expect(kDefaultCostumeButtonThemes['armenia']!.effectiveOrnament, 'taraz');
    expect(kDefaultCostumeButtonThemes['kurdistan']!.effectiveOrnament, 'kurd_coin');
    expect(kDefaultCostumeButtonThemes['turkey']!.effectiveOrnament, 'turkey_braid');
    expect(kDefaultCostumeButtonThemes['bosnia']!.effectiveOrnament, 'bosnia_braid');
    expect(kDefaultCostumeButtonThemes['central_asia']!.effectiveOrnament, 'stripes');
  });

  test('ThemeProvider styles all Material button themes using active country traditional costume', () {
    final provider = ThemeProvider();
    provider.switchTheme('bosnia');
    final bosniaCostume = provider.currentCostumeTheme!;
    expect(bosniaCostume.country, 'bosnia');

    final theme = provider.themeData;
    expect(theme.elevatedButtonTheme.style?.shape?.resolve({}), isA<TraditionalButtonBorder>());
    expect(theme.filledButtonTheme.style?.shape?.resolve({}), isA<TraditionalButtonBorder>());
    expect(theme.outlinedButtonTheme.style?.shape?.resolve({}), isA<TraditionalButtonBorder>());
    expect(theme.textButtonTheme.style?.shape?.resolve({}), isA<TraditionalButtonBorder>());
    expect(theme.iconButtonTheme.style?.shape?.resolve({}), isA<TraditionalButtonBorder>());
    expect(theme.floatingActionButtonTheme.shape, isA<TraditionalButtonBorder>());
    expect(theme.popupMenuTheme.shape, isA<TraditionalButtonBorder>());
    expect(theme.elevatedButtonTheme.style?.backgroundColor?.resolve({}), bosniaCostume.background);

    const customBosnia = CostumeButtonTheme(
      country: 'bosnia',
      costumeId: 'test-bosnia',
      costumeName: 'Test Bosnia Costume',
      nativeName: 'Test Bosnia',
      background: Color(0xFF223344),
      foreground: Color(0xFFFFFBF2),
      accent: Color(0xFFE0B040),
      accentForeground: Color(0xFF1B1410),
      secondary: Color(0xFF882233),
      border: Color(0xFFE0B040),
      pattern: 'stitch',
      motif: 'star',
    );
    CostumeThemeStore.instance.applyForTest(customBosnia);
    expect(provider.themeData.elevatedButtonTheme.style?.backgroundColor?.resolve({}), const Color(0xFF223344));
    CostumeThemeStore.instance.applyForTest(kDefaultCostumeButtonThemes['bosnia']!);
    provider.dispose();
  });

  testWidgets('Traditional buttons, textile bands, mini figures, and banner paint cleanly for all 11 countries', (tester) async {
    const themeIdByCountry = <String, String>{
      'armenia': 'armenia',
      'azerbaijan': 'azerbaidjan',
      'bosnia': 'bosnia',
      'central_asia': 'central asia',
      'georgia': 'georgia',
      'greece': 'grecia',
      'iran': 'iran',
      'kurdistan': 'kurdistan',
      'romania': 'romania',
      'serbia': 'serbia',
      'turkey': 'turcia',
    };

    for (final entry in themeIdByCountry.entries) {
      final costume = kDefaultCostumeButtonThemes[entry.key]!;
      final provider = ThemeProvider();
      provider.switchTheme(entry.value);
      await tester.pumpWidget(
        MaterialApp(
          theme: provider.themeData,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  TraditionalTextileBand(theme: costume),
                  const SizedBox(height: 8),
                  TraditionalCostumeBanner(
                    theme: costume,
                    countryLabel: entry.key,
                    onRefresh: () {},
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ElevatedButton.icon(onPressed: () {}, icon: const Icon(Icons.play_arrow), label: const Text('Play')),
                      FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.download), label: const Text('Download')),
                      OutlinedButton.icon(onPressed: () {}, icon: const Icon(Icons.favorite_border), label: const Text('Save')),
                      TextButton(onPressed: () {}, child: const Text('More')),
                      IconButton(onPressed: () {}, icon: const Icon(Icons.skip_next)),
                      CostumeMiniFigure(theme: costume),
                    ],
                  ),
                ],
              ),
            ),
            floatingActionButton: FloatingActionButton(onPressed: () {}, child: const Icon(Icons.my_location)),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TraditionalCostumeBanner), findsOneWidget);
      expect(find.byType(CostumeMiniFigure), findsNWidgets(2));
      provider.dispose();
    }
  });
}
