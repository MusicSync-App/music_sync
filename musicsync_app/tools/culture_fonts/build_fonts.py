"""Builds one display font per culture: Romanian / English text that looks written in that culture's own script.

Every source is an OFL font from Google Fonts (src/). A letter is replaced by the letter of the culture's alphabet
that looks like it (Armenian n = ո, Greek a = α ...), so it still reads as Latin. Accents (ă â î ș ț ç š ...) are
drawn here, on whatever letter stands there, so all of them exist in every font. The results are renamed, as the OFL asks.
    python build_fonts.py            -> ../../assets/fonts/Culture-<country>.ttf
"""
import os
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
from fontTools import subset
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.pens.recordingPen import DecomposingRecordingPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.boundsPen import BoundsPen

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'fonts')
ACCENTS = {}
for ch, base, mark in [(*'ăa', 'breve'), (*'âa', 'circ'), (*'îı', 'circ'), (*'șs', 'comma'), (*'țt', 'comma'), (*'şs', 'comma'), (*'ţt', 'comma'),
                       (*'çc', 'comma'), (*'ğg', 'breve'), (*'öo', 'dots'), (*'üu', 'dots'), (*'ëe', 'dots'), (*'äa', 'dots'), (*'šs', 'caron'),
                       (*'čc', 'caron'), (*'žz', 'caron'), (*'ćc', 'acute'), (*'éa', 'acute'), (*'áa', 'acute'), (*'íı', 'acute'), (*'óo', 'acute'),
                       (*'úu', 'acute'), (*'êe', 'circ'), (*'ûu', 'circ'), (*'ôo', 'circ'), (*'iı', 'dot'), (*'jȷ', 'dot')]:
    if ch == 'é': base = 'e'
    ACCENTS[ch] = (base, mark)
    if ch.upper() != ch and ch not in 'ij': ACCENTS[ch.upper()] = ({'ı': 'I', 'ȷ': 'J'}.get(base, base.upper()), mark)
ACCENTS['İ'] = ('I', 'dot')
LATIN = [chr(c) for c in range(32, 127)] + list('ıđĐæßñÑàèùìòåøœ·–—…„”“’‘«»×•©°‹›')

# what a Latin letter becomes: "latin native latin native ..."
def pairs(s): s = s.split(); return dict(zip(s[::2], s[1::2]))
CULTURES = {
    'romania': dict(src='monomakh', slant=0, map=pairs('a а e є i ї ı ї o о n н w ѡ z з A А E Є O Ѻ N И M М T Т I І Y Ѵ W Ѡ Z З K К')),
    'serbia': dict(src='ruslandisplay', map=pairs('')),
    'bosnia': dict(src='almendra', map=pairs('')),
    'greece': dict(src='gfsneohellenic', map=pairs('a α e ε i ι ı ι o ο u υ n η m μ d δ b β p ρ k κ t τ v ν w ω x χ y γ s σ E Σ D Δ A Α L Λ O Θ X Χ')),
    'georgia': dict(src='notoserifgeorgian', wght=700, map=pairs('b ხ d ძ g გ h ჩ o ი y ყ z ზ q ფ j ჟ 3 ვ S Ⴝ X Ⴟ U Ⴎ C Ⴀ Q Ⴍ Y Ⴤ O Ⴔ L Ⴑ H Ⴙ')),
    'armenia': dict(src='notoserifarmenian', wght=700, map=pairs('n ո u ս h հ o օ g ց q զ j յ ȷ յ l լ f ֆ d ժ t է S Տ L Լ U Ս O Օ E Ե P Բ Z Ձ Q Ք B Ֆ')),
    'turkey': dict(src='rakkas', nuqta=True, map={}),
    'azerbaijan': dict(src='lemonada', wght=600, nuqta=True, map={}),
    'iran': dict(src='arefruqaa', nuqta=True, kashida=True, map={}),
    'kurdistan': dict(src='marhey', wght=700, nuqta=True, kashida=True, map={}),
    'central_asia': dict(src='handjet', wght=700, nuqta=False, map={}, axes={'ELGR': 1, 'ELSH': 2}, xh=.57),
}


def poly(pen, pts):
    pen.moveTo(pts[0])
    for p in pts[1:]: pen.lineTo(p)
    pen.closePath()


def stroke(pen, pts, w):
    """a thick polyline as one closed outline (clockwise, as TrueType fills)"""
    up, dn = [], []
    for i, (x, y) in enumerate(pts):
        x0, y0 = pts[max(0, i - 1)]; x1, y1 = pts[min(len(pts) - 1, i + 1)]
        dx, dy = x1 - x0, y1 - y0; n = (dx * dx + dy * dy) ** .5 or 1
        up.append((round(x - dy / n * w / 2), round(y + dx / n * w / 2))); dn.append((round(x + dy / n * w / 2), round(y - dx / n * w / 2)))
    poly(pen, up + dn[::-1])


def draw_mark(pen, kind, cx, top, bottom, u, w, nuqta):
    """u: the size of a mark (about a quarter of the letter's height); w: its stroke"""
    import math
    y = top + u * .55
    dia = lambda x, yy, r: poly(pen, [(round(x), round(yy + r)), (round(x + r), round(yy)), (round(x), round(yy - r)), (round(x - r), round(yy))])
    if kind == 'breve': stroke(pen, [(cx + u * .85 * math.cos(a), y + u * .75 + u * .7 * math.sin(a)) for a in [math.pi + i * math.pi / 8 for i in range(9)]], w)
    elif kind == 'circ': stroke(pen, [(cx - u * .8, y), (cx, y + u * .75), (cx + u * .8, y)], w)
    elif kind == 'caron': stroke(pen, [(cx - u * .8, y + u * .75), (cx, y), (cx + u * .8, y + u * .75)], w)
    elif kind == 'acute': stroke(pen, [(cx - u * .3, y), (cx + u * .45, y + u * .85)], w)
    elif kind == 'dot': dia(cx, y + u * .3, w * .85 if nuqta else w * .75)
    elif kind == 'dots':
        for s in (-1, 1): dia(cx + s * u * .62, y + u * .3, w * .8)
    elif kind == 'comma': stroke(pen, [(cx + u * .22, bottom - u * .35), (cx + u * .16, bottom - u * .75), (cx - u * .22, bottom - u * 1.15)], w)


def build(cid, spec):
    font = TTFont(os.path.join(HERE, 'src', spec['src'] + '.ttf'))
    if 'fvar' in font:
        loc = {a.axisTag: a.defaultValue for a in font['fvar'].axes}
        if 'wght' in loc and spec.get('wght'): loc['wght'] = spec['wght']
        loc.update(spec.get('axes', {}))
        font = instantiateVariableFont(font, loc)
    want = set(map(ord, LATIN)) | set(map(ord, ACCENTS)) | {ord(v) for v in spec['map'].values()} | {0x237}
    opt = subset.Options(); opt.layout_features = ['kern']; opt.name_IDs = ['*']; opt.notdef_outline = True; opt.glyph_names = True; opt.hinting = False
    s = subset.Subsetter(opt); s.populate(unicodes=want); s.subset(font)
    cmap = dict(font.getBestCmap()); gs = font.getGlyphSet(); glyf = font['glyf']; hmtx = font['hmtx']
    upm = font['head'].unitsPerEm
    get = {ch: cmap.get(ord(spec['map'].get(ch, ch))) or cmap.get(ord(ch)) for ch in LATIN + ['ȷ']}
    def bounds(name):
        bp = BoundsPen(gs); gs[name].draw(bp); return bp.bounds
    xh = bounds(get['x'])[3]
    stem = max(upm * .055, min(upm * .11, (lambda b: b[2] - b[0])(bounds(get['l'])) * .5))
    u = xh * .30; w = max(stem * .62, upm * .05)
    new = {}
    def make(name, parts, adv, extra=None):
        pen = TTGlyphPen(None)
        for g in parts:
            rec = DecomposingRecordingPen(gs); gs[g].draw(rec); rec.replay(pen)
        if extra: extra(pen)
        glyf[name] = pen.glyph(); glyf[name].recalcBounds(glyf); hmtx[name] = (adv, glyf[name].xMin if glyf[name].numberOfContours else 0)
        new[name] = 1
    # base letters: under its own name, with the baseline stroke of Arabic writing where asked
    table = {}
    letters = 'abcdefghijklmnopqrstuvwxyzıȷ'
    for ch in LATIN + ['ȷ']:
        g = get.get(ch)
        if not g: continue
        if spec.get('kashida') and ch in letters:
            n = 'k_' + g; adv = hmtx[g][0]
            t = upm * .062
            make(n, [g], adv, lambda pen, adv=adv, t=t: poly(pen, [(-6, round(t)), (adv + 6, round(t)), (adv + 6, round(t * .1)), (round(adv * .5), round(-t * .25)), (-6, round(t * .1))]))
            g = n
        table[ch] = g
    gs = font.getGlyphSet()
    dotless = {'ı': table.get('ı'), 'ȷ': table.get('ȷ')}
    for ch, (base, mark) in ACCENTS.items():
        b = table.get(base) or dotless.get(base)
        native = cmap.get(ord(ch))
        if ch in 'ij' and not (spec.get('nuqta') and b): continue  # their own dot is right unless the script writes diamonds
        if not b: table[ch] = native; continue
        x0, y0, x1, y1 = bounds(b)
        n = 'acc_%04x' % ord(ch)
        make(n, [b], hmtx[b][0], lambda pen: draw_mark(pen, mark, (x0 + x1) / 2, y1, min(y0, 0), u, w, spec.get('nuqta')))
        table[ch] = n
    font.setGlyphOrder(font.getGlyphOrder() + [n for n in new if n not in font.getGlyphOrder()])
    for t in font['cmap'].tables:
        if t.isUnicode():
            t.cmap = {c: g for c, g in t.cmap.items() if c < 0x250 or 0x2000 <= c < 0x2100}
            t.cmap.update({ord(c): g for c, g in table.items() if g and (ord(c) < 0x10000)})
    for tag in ('GDEF', 'GSUB', 'STAT', 'MVAR', 'HVAR', 'avar', 'DSIG', 'meta', 'prep', 'fpgm', 'cvt '):
        if tag in font: del font[tag]
    font['maxp'].numGlyphs = len(font.getGlyphOrder())
    # one optical size in every culture: the lower case half an em tall (a little more for the narrow brick letters)
    upm = round(xh / spec.get('xh', .50)); font['head'].unitsPerEm = upm
    # room for the marks of capitals; the same line height in every culture (buttons must not jump when the theme changes)
    font['hhea'].ascent, font['hhea'].descent, font['hhea'].lineGap = round(upm * .98), -round(upm * .30), 0
    o = font['OS/2']; o.sTypoAscender, o.sTypoDescender, o.sTypoLineGap = font['hhea'].ascent, font['hhea'].descent, 0
    o.usWinAscent, o.usWinDescent = round(upm * 1.15), round(upm * .4)
    fam = 'Culture ' + cid.replace('_', ' ').title()
    lic = 'SIL Open Font License 1.1. Modified and renamed from %s (Google Fonts).' % spec['src']
    font['name'].names = []
    for i, v in {0: lic, 1: fam, 2: 'Regular', 4: fam, 6: fam.replace(' ', ''), 13: lic, 14: 'https://openfontlicense.org'}.items(): font['name'].setName(v, i, 3, 1, 0x409)
    out = os.path.join(OUT, f'Culture-{cid}.ttf'); font.save(out)
    print(f'{cid:13s} {os.path.getsize(out) // 1024:4d} KB')


if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    for c, sp in CULTURES.items(): build(c, sp)
