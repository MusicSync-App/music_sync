import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsync_app/radio/song_recognizer.dart';
import 'package:musicsync_app/themes/app_themes.dart';
import 'package:musicsync_app/themes/costume_button_theme.dart';
import 'package:musicsync_app/themes/costume_notification.dart';
import 'package:musicsync_app/themes/culture_style.dart';
import 'package:musicsync_app/themes/theme_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _loadFonts() async {
  for (final f in kCultureFonts.values) {
    final loader = FontLoader(f.family)..addFont(Future.value(ByteData.sublistView(File(f.asset).readAsBytesSync())));
    await loader.load();
  }
  final icons = Directory('${Platform.environment['FLUTTER_ROOT'] ?? ''}/bin/cache/artifacts/material_fonts');
  for (final (family, file) in [('MaterialIcons', 'MaterialIcons-Regular.otf'), ('Roboto', 'Roboto-Regular.ttf')]) {
    final f = File('${icons.path}/$file');
    if (f.existsSync()) await (FontLoader(family)..addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())))).load();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('the song a station sends stands next to its name; its own name, ads and links do not', () {
    expect(radioSongLabel('Queen - Bohemian Rhapsody', stationName: 'Kiss FM'), 'Queen – Bohemian Rhapsody');
    expect(radioSongLabel('Kiss FM - Queen - Radio Ga Ga', stationName: 'Kiss FM'), 'Queen – Radio Ga Ga');
    expect(radioSongLabel('Saban Saulic - Saban Saulic - Ako imam pravo', stationName: 'STIL RADIO'), 'Saban Saulic – Ako imam pravo');
    expect(radioSongLabel('Simon &amp; Garfunkel - Cecilia', stationName: 'X'), 'Simon & Garfunkel – Cecilia');
    expect(radioSongLabel('Marș triumfal', stationName: 'Radio Clasic'), 'Marș triumfal');
    expect(radioSongLabel('Kiss FM', stationName: 'Kiss FM 100.6'), isNull);
    expect(radioSongLabel('Kiss FM', stationName: 'Kiss FM'), isNull);
    expect(radioSongLabel(' - ', stationName: 'Kiss FM'), isNull);
    expect(radioSongLabel('www.kissfm.ro', stationName: 'Kiss FM'), isNull);
    expect(radioSongLabel('advert', stationName: 'Kiss FM'), isNull);
    expect(radioSongLabel(null), isNull);
  });

  test('every culture of the portal has its lettering, with the Romanian letters in it', () {
    for (final country in kDefaultCostumeButtonThemes.keys) {
      final font = cultureFontFor(country);
      expect(font, isNotNull, reason: country);
      final cmap = _codepoints(File(font!.asset).readAsBytesSync());
      for (final c in 'aăâbcdefghiîjklmnopqrsștțuvwxyzAĂÂIÎSȘTȚ0123456789.,!?–&'.runes) {
        expect(cmap.contains(c), isTrue, reason: '$country: ${String.fromCharCode(c)}');
      }
    }
  });

  test('small texts in the colour of a thread are always readable on the card', () {
    double ratio(Color a, Color b) {
      final x = a.computeLuminance() + 0.05, y = b.computeLuminance() + 0.05;
      return x > y ? x / y : y / x;
    }

    for (final bg in appThemes.values.map((t) => t.cardBackground)) {
      for (final thread in const [Color(0xFF141210), Color(0xFFB3202A), Color(0xFF1E4E8A), Color(0xFFC9A13B), Color(0xFFF2EEE6)]) {
        expect(ratio(readableOn(thread, bg), bg), greaterThanOrEqualTo(4.5));
      }
    }
  });

  test('a country added by the user has embroidered buttons too, and the lettering nearest to it', () {
    final t = appThemes['grecia']!;
    final own = costumeFromCountryTheme(CountryTheme(
      id: 'user_bg', name: 'Bulgaria', scaffoldBackground: t.scaffoldBackground, textColor: t.textColor, accentColor: const Color(0xFF00966E),
      cardBackground: t.cardBackground, playerMoods: t.playerMoods, photoFolder: 'user_bg',
    ));
    expect(own.costumeId, isEmpty);
    expect(cultureFontFor(own.country)?.family, 'CultureSerbia');
  });

  testWidgets('gallery: the controls of the app and its notification, in every culture', (tester) async {
    await tester.runAsync(_loadFonts);
    final out = Directory('build/culture_gallery')..createSync(recursive: true);
    tester.view.physicalSize = const Size(900, 1240);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    final provider = ThemeProvider();
    for (final id in appThemes.keys.toList()) {
      final costume = CostumeThemeStore.instance.forTheme(id, themeName: appThemes[id]!.name);
      if (costume == null) continue;
      provider.switchTheme(id);
      final art = await tester.runAsync(() => renderCostumeNotification(costume));
      final key = GlobalKey();
      await tester.pumpWidget(MaterialApp(
        key: ValueKey(id), // no animation from the culture before
        debugShowCheckedModeBanner: false,
        theme: provider.themeData,
        home: RepaintBoundary(key: key, child: _Gallery(costume: costume, name: appThemes[id]!.name, art: art!)),
      ));
      await tester.runAsync(() async {
        for (final e in find.byType(Image).evaluate()) {
          await precacheImage((e.widget as Image).image, e);
        }
      });
      await tester.pump(const Duration(milliseconds: 400));
      expect(tester.takeException(), isNull, reason: id);
      // the icon of a button on a row stands out from the button (a ListTile used to repaint it)
      final play = tester.element(find.byIcon(Icons.play_arrow).last);
      final ink = IconTheme.of(play).color!;
      expect((ink.computeLuminance() - costume.iconFill.computeLuminance()).abs(), greaterThan(0.25), reason: id);
      await tester.runAsync(() async {
        final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 2);
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        File('${out.path}/${costume.country}.png').writeAsBytesSync(png!.buffer.asUint8List());
      });
    }
    expect(out.listSync().length, greaterThanOrEqualTo(11));
  });
}

/// The characters of a font (its cmap, format 4), read directly from the file.
Set<int> _codepoints(Uint8List bytes) {
  final d = ByteData.sublistView(bytes);
  int? cmap;
  for (var i = 0; i < d.getUint16(4); i++) {
    if (String.fromCharCodes(bytes, 12 + i * 16, 16 + i * 16) == 'cmap') cmap = d.getUint32(12 + i * 16 + 8);
  }
  final out = <int>{};
  for (var i = 0; i < d.getUint16(cmap! + 2); i++) {
    final t = cmap + d.getUint32(cmap + 4 + i * 8 + 4);
    if (d.getUint16(t) != 4) continue;
    final n = d.getUint16(t + 6) ~/ 2;
    for (var s = 0; s < n; s++) {
      final end = d.getUint16(t + 14 + s * 2), start = d.getUint16(t + 16 + n * 2 + s * 2);
      for (var c = start; c <= end && c != 0xFFFF; c++) {
        out.add(c);
      }
    }
  }
  return out;
}

class _Gallery extends StatelessWidget {
  final CostumeButtonTheme costume;
  final String name;
  final Map<String, List<int>> art;
  const _Gallery({required this.costume, required this.name, required this.art});

  Widget _img(String n, double size) => Image.memory(Uint8List.fromList(art[n]!), width: size, height: size);

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text('MusicSync · $name'),
            actions: [IconButton(icon: const Icon(Icons.palette_outlined), onPressed: () {}), PopupMenuButton(itemBuilder: (_) => [])],
            bottom: const TabBar(tabs: [Tab(text: 'Hartă'), Tab(text: 'Favorite'), Tab(text: 'Melodii')]),
          ),
          floatingActionButton: FloatingActionButton.small(onPressed: () {}, child: const Icon(Icons.my_location)),
          body: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                ElevatedButton(onPressed: () {}, child: const Text('Redă melodia')),
                FilledButton.icon(onPressed: () {}, icon: const Icon(Icons.download), label: const Text('Descarcă')),
                OutlinedButton(onPressed: () {}, child: const Text('Caută țara')),
                TextButton(onPressed: () {}, child: const Text('Înapoi')),
                Chip(label: const Text('Artiști')),
                ChoiceChip(label: const Text('Chill'), selected: true, onSelected: (_) {}),
              ]),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.radio),
                title: const Text('Radio Romantic FM'),
                subtitle: const Text('București · 101.9'),
                trailing: IconButton(icon: const Icon(Icons.play_arrow), onPressed: () {}),
              ),
              Row(children: [
                Switch(value: true, onChanged: (_) {}),
                Checkbox(value: true, onChanged: (_) {}),
                Expanded(child: Slider(value: 0.4, onChanged: (_) {})),
              ]),
              SegmentedButton(segments: const [
                ButtonSegment(value: 1, label: Text('Microfon')),
                ButtonSegment(value: 2, label: Text('Stream')),
              ], selected: const {1}, onSelectionChanged: (_) {}),
              const SizedBox(height: 14),
              // the notification as CostumeNotification.kt lays it out
              SizedBox(
                height: 148,
                child: Stack(fit: StackFit.expand, children: [
                  Image.memory(Uint8List.fromList(art['bg_big']!), fit: BoxFit.fill),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 17, 14, 13),
                    child: Column(children: [
                      Row(children: [
                        _img('radio', 48),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('Maria Tănase – Ciuleandra', maxLines: 1, style: cultureText(costume, TextStyle(color: costume.foreground, fontSize: 18))),
                            Text('Radio România Folclor', style: cultureText(costume, TextStyle(color: costume.foreground.withValues(alpha: 0.85), fontSize: 13))),
                          ]),
                        ),
                      ]),
                      const Spacer(),
                      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        for (final n in ['prev', 'pause', 'stop', 'next']) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: _img(n, 50)),
                      ]),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}
