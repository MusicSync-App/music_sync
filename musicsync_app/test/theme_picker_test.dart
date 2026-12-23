import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:musicsync_app/main.dart';
import 'package:musicsync_app/themes/app_themes.dart';
import 'package:musicsync_app/themes/costume_button_theme.dart';
import 'package:musicsync_app/themes/culture_style.dart';
import 'package:musicsync_app/themes/theme_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('the theme picker shows every country in its own costume and lettering', (tester) async {
    // the app keeps timers for its whole life (updates, the player): stopped at the end of the test
    final timers = <Timer>[];
    T keep<T extends Timer>(T t) {
      timers.add(t);
      return t;
    }
    await runZoned(() async {
    SharedPreferences.setMockInitialValues({});
    for (final c in ['dev.fluttercommunity.plus/connectivity', 'dev.fluttercommunity.plus/connectivity_status', 'flutter.baseflow.com/permissions/methods']) {
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(MethodChannel(c), (call) async => call.method == 'check' ? ['wifi'] : null);
    }
    for (final f in kCultureFonts.values) {
      await tester.runAsync((FontLoader(f.family)..addFont(Future.value(ByteData.sublistView(File(f.asset).readAsBytesSync())))).load);
    }
    final fonts = '${Platform.environment['FLUTTER_ROOT']}/bin/cache/artifacts/material_fonts';
    for (final (family, file) in [('MaterialIcons', 'MaterialIcons-Regular.otf'), ('Roboto', 'Roboto-Regular.ttf')]) {
      await tester.runAsync((FontLoader(family)..addFont(Future.value(ByteData.sublistView(File('$fonts/$file').readAsBytesSync())))).load);
    }
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.625;
    addTearDown(tester.view.reset);
    final key = GlobalKey();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => GlobalAudioState.instance),
      ],
      child: RepaintBoundary(key: key, child: const MusicSyncApp()),
    ));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byIcon(Icons.palette_outlined));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final name = tester.widget<Text>(find.text('România'));
    expect(name.style?.fontFamily, 'CultureRomania');
    expect(tester.widget<Text>(find.text('Srbija')).style?.fontFamily, 'CultureSerbia');
    await tester.runAsync(() async {
      final image = await (key.currentContext!.findRenderObject() as RenderRepaintBoundary).toImage(pixelRatio: 1.3);
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('build/culture_gallery').createSync(recursive: true);
      File('build/theme_picker.png').writeAsBytesSync(png!.buffer.asUint8List());
    });
    await tester.tap(find.text('România'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(CultureStyle.of(tester.element(find.text('MusicSync Hub')))?.country, 'romania');
    expect(CostumeThemeStore.instance.forTheme('user_ro')?.country, 'romania');
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 30));
    }, zoneSpecification: ZoneSpecification(
      createPeriodicTimer: (_, parent, zone, d, f) => keep(parent.createPeriodicTimer(zone, d, f)),
      createTimer: (_, parent, zone, d, f) => keep(parent.createTimer(zone, d, f)),
    ));
    for (final t in timers) {
      t.cancel();
    }
  });

  testWidgets('the full name of the user is seen in every culture, also with large text on a narrow phone', (tester) async {
    SharedPreferences.setMockInitialValues({});
    for (final f in kCultureFonts.values) {
      await tester.runAsync((FontLoader(f.family)..addFont(Future.value(ByteData.sublistView(File(f.asset).readAsBytesSync())))).load);
    }
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final provider = ThemeProvider();
    for (final id in appThemes.keys.toList()) {
      provider.switchTheme(id);
      for (final name in ['Eric Ratiu', 'Alexandrina Constantinescu-Popovici']) {
        await tester.pumpWidget(MaterialApp(
          key: ValueKey('$id$name'),
          theme: provider.themeData,
          builder: (context, child) => MediaQuery(data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.3)), child: child!),
          home: Builder(builder: (context) => Scaffold(
            appBar: AppBar(
              toolbarHeight: HubTitle.barHeight(context),
              title: HubTitle(userName: name),
              actions: [IconButton(icon: const Icon(Icons.palette_outlined), onPressed: () {}), IconButton(icon: const Icon(Icons.more_vert), onPressed: () {}), const SizedBox(width: 4)],
            ),
          )),
        ));
        expect(tester.takeException(), isNull, reason: '$id $name');
        final text = tester.getRect(find.text(name));
        expect(text.right, lessThanOrEqualTo(tester.getRect(find.byType(IconButton).first).left), reason: '$id: $name runs under the buttons');
        expect(text.bottom, lessThanOrEqualTo(tester.getRect(find.byType(AppBar)).bottom), reason: '$id: $name falls out of the bar');
        expect(tester.renderObject<RenderParagraph>(find.text(name)).didExceedMaxLines, isFalse, reason: id);
      }
    }
  });
}
