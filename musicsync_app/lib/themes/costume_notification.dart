import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'costume_button_theme.dart';
import 'culture_style.dart';

/// Desenează butoanele și pânza notificării playerului cu exact aceleași
/// ornamente ca butoanele aplicației și le dă părții Android
/// (CostumeNotification.kt), care scrie melodia cu litera culturii.
class CostumeNotification {
  CostumeNotification._();

  static const MethodChannel _channel = MethodChannel('musicsync/costume_notification');
  static const String _kEnabled = 'costume_notification_enabled';

  /// Crește la schimbarea desenelor: fișierele din versiunea veche se refac.
  static const int _version = 1;

  static final ValueNotifier<bool> enabled = ValueNotifier(true);
  static CostumeButtonTheme? _wanted;
  static String? _done;
  static bool _running = false;

  static Future<void> init() async {
    enabled.value = (await SharedPreferences.getInstance()).getBool(_kEnabled) ?? true;
  }

  static Future<void> setEnabled(bool value) async {
    enabled.value = value;
    await (await SharedPreferences.getInstance()).setBool(_kEnabled, value);
    if (_wanted != null) apply(_wanted!);
  }

  /// Îmbracă notificarea în [costume] (dacă nu e deja).
  static void apply(CostumeButtonTheme costume) {
    if (!Platform.isAndroid) return;
    _wanted = costume;
    if (!_running) unawaited(_run());
  }

  static Future<void> _run() async {
    _running = true;
    try {
      while (true) {
        final costume = _wanted!;
        final on = enabled.value;
        final key = '$_version|$on|${jsonEncode(costume.toJson())}';
        if (key == _done) return;
        await _write(costume, on).timeout(const Duration(seconds: 20));
        _done = key;
      }
    } catch (e) {
      debugPrint('[CostumeNotification] $e');
    } finally {
      _running = false;
    }
  }

  static Future<void> _write(CostumeButtonTheme costume, bool on) async {
    // getApplicationSupportDirectory = filesDir pe Android
    final root = Directory('${(await getApplicationSupportDirectory()).path}/costume_notification');
    final hash = jsonEncode(costume.toJson()).hashCode.toUnsigned(32).toRadixString(16);
    final dir = Directory('${root.path}/v$_version-$hash');
    if (!await File('${dir.path}/done').exists()) {
      await dir.create(recursive: true);
      for (final e in (await renderCostumeNotification(costume)).entries) {
        await File('${dir.path}/${e.key}.png').writeAsBytes(e.value);
      }
      await File('${dir.path}/done').writeAsString('');
    }
    final font = cultureFontFor(costume.country);
    await File('${root.path}/style.json').writeAsString(
      jsonEncode({
        'enabled': on,
        'dir': dir.path,
        'foreground': costume.foreground.toARGB32(),
        'font': font?.asset ?? '',
        'bold': font?.thin ?? true,
      }),
      flush: true,
    );
    await _channel.invokeMethod('reload');
    // desenele costumelor vechi nu mai trebuie
    for (final d in root.listSync()) {
      if (d is Directory && d.path != dir.path) d.deleteSync(recursive: true);
    }
  }
}

Future<List<int>> _png(Size size, double scale, void Function(Canvas) draw) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)..scale(scale);
  draw(canvas);
  final picture = recorder.endRecording();
  final image = await picture.toImage((size.width * scale).round(), (size.height * scale).round());
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  image.dispose();
  picture.dispose();
  return bytes!.buffer.asUint8List();
}

void _paintButton(Canvas canvas, CostumeButtonTheme c, Rect rect, IconData icon, double radius) {
  final border = TraditionalButtonBorder(theme: c, borderRadius: radius, compact: true, overrideBorderColor: c.iconBorder);
  canvas.drawPath(border.getOuterPath(rect), Paint()..color = c.iconFill);
  border.paint(canvas, rect);
  final glyph = TextPainter(
    text: TextSpan(
      text: String.fromCharCode(icon.codePoint),
      style: TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: rect.height * 0.62, color: c.iconForeground),
    ),
    textDirection: TextDirection.ltr,
  )..layout();
  glyph.paint(canvas, rect.center - Offset(glyph.width / 2, glyph.height / 2));
}

/// Pânza: culoarea costumului, chenarul lui și câte o bandă brodată sus și jos.
void _paintCloth(Canvas canvas, CostumeButtonTheme c, Size size, {required double band, required double radius}) {
  final rect = Offset.zero & size;
  final shape = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  canvas.save();
  canvas.clipRRect(shape);
  canvas.drawRect(rect, Paint()..color = c.background);
  if (band > 0) {
    paintTextileBand(canvas, Size(size.width, band), c);
    canvas.translate(0, size.height - band);
    paintTextileBand(canvas, Size(size.width, band), c);
  }
  canvas.restore();
  canvas.drawRRect(
    shape.deflate(1),
    Paint()
      ..color = c.border
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2,
  );
}

/// Toate desenele notificării, ca PNG (nume -> octeți).
Future<Map<String, List<int>>> renderCostumeNotification(CostumeButtonTheme c) async {
  const button = Size(50, 50);
  const big = Size(340, 148);
  const small = Size(340, 48);
  Future<List<int>> icon(IconData i) =>
      _png(button, 3, (canvas) => _paintButton(canvas, c, (Offset.zero & button).deflate(1), i, 14));
  return {
    'bg_big': await _png(big, 2.5, (canvas) => _paintCloth(canvas, c, big, band: 11, radius: 16)),
    'bg_small': await _png(small, 2.5, (canvas) => _paintCloth(canvas, c, small, band: 0, radius: 12)),
    'play': await icon(Icons.play_arrow),
    'pause': await icon(Icons.pause),
    'stop': await icon(Icons.stop),
    'next': await icon(Icons.skip_next),
    'prev': await icon(Icons.skip_previous),
    'radio': await icon(Icons.radio),
  };
}
