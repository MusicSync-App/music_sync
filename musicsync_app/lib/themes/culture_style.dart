import 'package:flutter/material.dart';

import 'costume_button_theme.dart';

/// Fontul fiecărei culturi: textul rămâne în română / engleză, dar literele
/// arată ca scrisul acelei culturi (litere grecești, armenești, georgiene,
/// chirilice vechi...). Generate de tools/culture_fonts/build_fonts.py.
class CultureFont {
  final String family;
  final String asset;

  /// Literă subțire, cu o singură grosime: pe butoane se îngroașă.
  final bool thin;
  const CultureFont(this.family, this.asset, {this.thin = false});
}

const Map<String, CultureFont> kCultureFonts = {
  'romania': CultureFont('CultureRomania', 'assets/fonts/Culture-romania.ttf', thin: true),
  'serbia': CultureFont('CultureSerbia', 'assets/fonts/Culture-serbia.ttf'),
  'bosnia': CultureFont('CultureBosnia', 'assets/fonts/Culture-bosnia.ttf'),
  'greece': CultureFont('CultureGreece', 'assets/fonts/Culture-greece.ttf'),
  'georgia': CultureFont('CultureGeorgia', 'assets/fonts/Culture-georgia.ttf'),
  'armenia': CultureFont('CultureArmenia', 'assets/fonts/Culture-armenia.ttf'),
  'turkey': CultureFont('CultureTurkey', 'assets/fonts/Culture-turkey.ttf'),
  'azerbaijan': CultureFont('CultureAzerbaijan', 'assets/fonts/Culture-azerbaijan.ttf'),
  'iran': CultureFont('CultureIran', 'assets/fonts/Culture-iran.ttf', thin: true),
  'kurdistan': CultureFont('CultureKurdistan', 'assets/fonts/Culture-kurdistan.ttf'),
  'central_asia': CultureFont('CultureCentralAsia', 'assets/fonts/Culture-central_asia.ttf'),
};

/// Țările adăugate de utilizator scriu cu litera celei mai apropiate culturi.
const Map<String, List<String>> _nearby = {
  'romania': ['RO', 'MD'],
  'serbia': ['RS', 'ME', 'MK', 'BG', 'RU', 'UA', 'BY'],
  'bosnia': ['BA', 'HR', 'SI'],
  'greece': ['GR', 'CY', 'AL'],
  'georgia': ['GE'],
  'armenia': ['AM'],
  'turkey': ['TR'],
  'azerbaijan': ['AZ'],
  'iran': ['IR', 'AF', 'PK', 'TJ'],
  'kurdistan': ['IQ', 'SY', 'LB', 'JO', 'EG', 'SA', 'AE', 'KW', 'QA', 'YE', 'OM', 'PS', 'MA', 'DZ', 'TN', 'LY', 'SD'],
  'central_asia': ['UZ', 'KZ', 'KG', 'TM', 'MN'],
};

/// [country] = țara din portal ('greece') sau codul ISO al unei țări adăugate.
CultureFont? cultureFontFor(String? country) {
  if (country == null || country.isEmpty) return null;
  final own = kCultureFonts[country];
  if (own != null) return own;
  final code = country.toUpperCase();
  for (final e in _nearby.entries) {
    if (e.value.contains(code)) return kCultureFonts[e.key];
  }
  return null;
}

/// [color] împins spre alb sau negru doar cât trebuie ca să se citească pe
/// [background]: multe costume au fire (bleumarin, vișiniu) aproape de fundal.
Color readableOn(Color color, Color background, {double contrast = 4.5}) {
  double ratio(Color c) {
    final a = c.computeLuminance() + 0.05, b = background.computeLuminance() + 0.05;
    return a > b ? a / b : b / a;
  }

  final towards = background.computeLuminance() > 0.35 ? Colors.black : Colors.white;
  for (var t = 0.0; t < 1; t += 0.08) {
    final c = Color.lerp(color, towards, t)!;
    if (ratio(c) >= contrast) return c;
  }
  return towards;
}

/// Stilul de scris al costumului: [base] cu litera culturii lui.
TextStyle cultureText(CostumeButtonTheme? costume, [TextStyle base = const TextStyle()]) {
  final font = cultureFontFor(costume?.country);
  if (font == null) return base;
  return base.copyWith(
    fontFamily: font.family,
    fontWeight: font.thin ? FontWeight.w700 : FontWeight.w400,
    letterSpacing: costume!.country == 'central_asia' ? 0.6 : 0.1,
  );
}

/// Un titlu pe un rând care se micșorează cât să încapă, în loc să fie tăiat:
/// unele litere sunt late, iar textul telefonului poate fi mărit din setări.
class FitTitle extends StatelessWidget {
  final String text;
  final TextStyle? style;
  final Alignment alignment;
  const FitTitle(this.text, {super.key, this.style, this.alignment = Alignment.centerLeft});

  @override
  Widget build(BuildContext context) =>
      FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: Text(text, maxLines: 1, style: style));
}

/// Costumul temei curente, la îndemâna oricărui widget, inclusiv în dialoguri,
/// foi și ecrane deschise peste cel principal.
class CultureStyle extends ThemeExtension<CultureStyle> {
  final CostumeButtonTheme? costume;
  const CultureStyle(this.costume);

  static CostumeButtonTheme? of(BuildContext context) => Theme.of(context).extension<CultureStyle>()?.costume;

  @override
  CultureStyle copyWith({CostumeButtonTheme? costume}) => CultureStyle(costume ?? this.costume);

  @override
  CultureStyle lerp(covariant CultureStyle? other, double t) => t < 0.5 || other == null ? this : other;
}

/// Bumbul unui slider: un romb brodat, ca pe costum.
class CostumeSliderThumb extends SliderComponentShape {
  final CostumeButtonTheme costume;
  final double radius;
  const CostumeSliderThumb(this.costume, {this.radius = 10});

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => Size.fromRadius(radius);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    Path diamond(double r) => Path()
      ..moveTo(center.dx, center.dy - r)
      ..lineTo(center.dx + r, center.dy)
      ..lineTo(center.dx, center.dy + r)
      ..lineTo(center.dx - r, center.dy)
      ..close();
    final r = radius * (1 + 0.2 * activationAnimation.value);
    context.canvas
      ..drawPath(diamond(r), Paint()..color = costume.border)
      ..drawPath(diamond(r * 0.72), Paint()..color = costume.background)
      ..drawPath(diamond(r * 0.32), Paint()..color = costume.accent);
  }
}
