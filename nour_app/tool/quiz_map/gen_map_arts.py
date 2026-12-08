#!/usr/bin/env python3
"""
Quiz History map arts: SVG -> native Flutter painters.

Every `tool/quiz_map/svg/<keyword>.svg` becomes a `UIMapArt` built from plain
`dart:ui` Path calls (no SVG parsing at runtime), plus a ready-made widget
`UIMap<Keyword>`, in:

    lib/src/core/design_system/src/components/quiz_map/ui_map_arts.dart

The file name (without .svg) is the KEYWORD used in the map scenes stored in
Supabase (`qh_chapters.map` -> layers[].k). See docs/quiz_history/MAP_FORMAT.md.

Adding / replacing an art:
  1. In Figma, select the layer (e.g. "ch2-Nuh-Village"), Export -> SVG
     (uncheck "Include id attribute" is fine, keep "Outline text").
  2. Save it as tool/quiz_map/svg/<keyword>.svg (snake_case: village.svg).
  3. Run `make gen-map-arts` (or: python3 tool/quiz_map/gen_map_arts.py).

Supported SVG: path, rect, circle, ellipse, polygon, polyline, line, g;
fill / stroke colours with opacity, fill-rule, group opacity, transforms
(matrix, translate, scale, rotate) and linear/radial gradients. Masks, filters
and clip paths are ignored (a warning is printed).
"""
import math
import os
import re
import sys
import xml.etree.ElementTree as ET

HERE = os.path.dirname(os.path.abspath(__file__))
SVG_DIR = os.path.join(HERE, 'svg')
OUT = os.path.normpath(os.path.join(
    HERE, '../../lib/src/core/design_system/src/components/quiz_map/ui_map_arts.dart'))

warnings = []


def fmt(v):
    v = round(float(v), 2)
    if v == int(v):
        return f'{int(v)}.0' if abs(v) < 1e15 else str(v)
    return f'{v}'


def strip_ns(tag):
    return tag.split('}', 1)[-1]


# ----------------------------------------------------------------------------
# Colours / styles
# ----------------------------------------------------------------------------
NAMED = {'black': '000000', 'white': 'FFFFFF', 'red': 'FF0000', 'green': '008000', 'blue': '0000FF',
         'transparent': None, 'none': None}


def parse_color(value):
    if value is None:
        return None
    value = value.strip()
    if value in NAMED:
        return NAMED[value]
    m = re.fullmatch(r'#([0-9a-fA-F]{3})', value)
    if m:
        return ''.join(c * 2 for c in m.group(1)).upper()
    m = re.fullmatch(r'#([0-9a-fA-F]{6})', value)
    if m:
        return m.group(1).upper()
    m = re.fullmatch(r'rgba?\(([^)]*)\)', value)
    if m:
        parts = [p.strip() for p in m.group(1).split(',')]
        return ''.join(f'{int(float(p)):02X}' for p in parts[:3])
    warnings.append(f'unsupported colour {value!r}, using black')
    return '000000'


def argb(rgb, alpha):
    a = max(0, min(255, round(alpha * 255)))
    return f'0x{a:02X}{rgb}'


def style_of(el, inherited):
    st = dict(inherited)
    style = {}
    if el.get('style'):
        for part in el.get('style').split(';'):
            if ':' in part:
                k, v = part.split(':', 1)
                style[k.strip()] = v.strip()
    for key in ('fill', 'stroke', 'fill-opacity', 'stroke-opacity', 'stroke-width', 'fill-rule',
                'stroke-linecap', 'stroke-linejoin'):
        v = style.get(key, el.get(key))
        if v is not None:
            st[key] = v
    op = style.get('opacity', el.get('opacity'))
    st['opacity'] = st.get('opacity', 1.0) * (float(op) if op is not None else 1.0)
    return st


# ----------------------------------------------------------------------------
# Transforms
# ----------------------------------------------------------------------------
def mat_mul(a, b):
    # 2D affine [a b c d e f] (x' = a x + c y + e, y' = b x + d y + f)
    return [a[0] * b[0] + a[2] * b[1], a[1] * b[0] + a[3] * b[1],
            a[0] * b[2] + a[2] * b[3], a[1] * b[2] + a[3] * b[3],
            a[0] * b[4] + a[2] * b[5] + a[4], a[1] * b[4] + a[3] * b[5] + a[5]]


IDENTITY = [1, 0, 0, 1, 0, 0]


def parse_transform(value):
    m = list(IDENTITY)
    if not value:
        return m
    for name, args in re.findall(r'(\w+)\s*\(([^)]*)\)', value):
        n = [float(x) for x in re.findall(r'-?[\d.]+(?:e-?\d+)?', args)]
        if name == 'matrix':
            t = n
        elif name == 'translate':
            t = [1, 0, 0, 1, n[0], n[1] if len(n) > 1 else 0]
        elif name == 'scale':
            t = [n[0], 0, 0, n[1] if len(n) > 1 else n[0], 0, 0]
        elif name == 'rotate':
            r = math.radians(n[0])
            t = [math.cos(r), math.sin(r), -math.sin(r), math.cos(r), 0, 0]
            if len(n) == 3:
                t = mat_mul(mat_mul([1, 0, 0, 1, n[1], n[2]], t), [1, 0, 0, 1, -n[1], -n[2]])
        else:
            warnings.append(f'unsupported transform {name}')
            continue
        m = mat_mul(m, t)
    return m


# ----------------------------------------------------------------------------
# Path data -> Dart calls (absolute coordinates)
# ----------------------------------------------------------------------------
TOKEN = re.compile(r'[MmLlHhVvCcSsQqTtAaZz]|-?(?:\d+\.?\d*|\.\d+)(?:[eE][-+]?\d+)?')
ARGS = {'M': 2, 'L': 2, 'H': 1, 'V': 1, 'C': 6, 'S': 4, 'Q': 4, 'T': 2, 'A': 7, 'Z': 0}


def path_calls(d):
    tokens = TOKEN.findall(d)
    calls = []
    i = 0
    cmd = None
    cx = cy = sx = sy = 0.0
    lcx = lcy = None   # last cubic control (for S)
    lqx = lqy = None   # last quadratic control (for T)

    def num():
        nonlocal i
        v = float(tokens[i])
        i += 1
        return v

    def flag():
        # arc flags can be glued: "a1 1 0 1112 3"
        nonlocal i
        t = tokens[i]
        if t in ('0', '1'):
            i += 1
            return int(t)
        tokens[i] = t[1:]
        return int(t[0])

    while i < len(tokens):
        t = tokens[i]
        if re.fullmatch(r'[A-Za-z]', t):
            cmd = t
            i += 1
            if cmd in 'Zz':
                calls.append('close()')
                cx, cy = sx, sy
                lcx = lqx = None
                continue
        elif cmd is None:
            raise ValueError('path data must start with a command')
        rel = cmd.islower()
        c = cmd.upper()
        ox, oy = (cx, cy) if rel else (0.0, 0.0)
        if c == 'M':
            cx, cy = num() + ox, num() + oy
            sx, sy = cx, cy
            calls.append(f'moveTo({fmt(cx)}, {fmt(cy)})')
            cmd = 'l' if rel else 'L'   # implicit lineto
            lcx = lqx = None
        elif c == 'L':
            cx, cy = num() + ox, num() + oy
            calls.append(f'lineTo({fmt(cx)}, {fmt(cy)})')
            lcx = lqx = None
        elif c == 'H':
            cx = num() + (cx if rel else 0)
            calls.append(f'lineTo({fmt(cx)}, {fmt(cy)})')
            lcx = lqx = None
        elif c == 'V':
            cy = num() + (cy if rel else 0)
            calls.append(f'lineTo({fmt(cx)}, {fmt(cy)})')
            lcx = lqx = None
        elif c == 'C':
            x1, y1, x2, y2 = num() + ox, num() + oy, num() + ox, num() + oy
            cx, cy = num() + ox, num() + oy
            calls.append(f'cubicTo({fmt(x1)}, {fmt(y1)}, {fmt(x2)}, {fmt(y2)}, {fmt(cx)}, {fmt(cy)})')
            lcx, lcy, lqx = x2, y2, None
        elif c == 'S':
            x1, y1 = (2 * cx - lcx, 2 * cy - lcy) if lcx is not None else (cx, cy)
            x2, y2 = num() + ox, num() + oy
            cx, cy = num() + ox, num() + oy
            calls.append(f'cubicTo({fmt(x1)}, {fmt(y1)}, {fmt(x2)}, {fmt(y2)}, {fmt(cx)}, {fmt(cy)})')
            lcx, lcy, lqx = x2, y2, None
        elif c == 'Q':
            x1, y1 = num() + ox, num() + oy
            cx, cy = num() + ox, num() + oy
            calls.append(f'quadraticBezierTo({fmt(x1)}, {fmt(y1)}, {fmt(cx)}, {fmt(cy)})')
            lqx, lqy, lcx = x1, y1, None
        elif c == 'T':
            x1, y1 = (2 * cx - lqx, 2 * cy - lqy) if lqx is not None else (cx, cy)
            cx, cy = num() + ox, num() + oy
            calls.append(f'quadraticBezierTo({fmt(x1)}, {fmt(y1)}, {fmt(cx)}, {fmt(cy)})')
            lqx, lqy, lcx = x1, y1, None
        elif c == 'A':
            rx, ry, rot = num(), num(), num()
            large, sweep = flag(), flag()
            cx, cy = num() + ox, num() + oy
            calls.append(f'arcToPoint(Offset({fmt(cx)}, {fmt(cy)}), radius: Radius.elliptical({fmt(rx)}, {fmt(ry)}), '
                         f'rotation: {fmt(rot)}, largeArc: {"true" if large else "false"}, '
                         f'clockwise: {"true" if sweep else "false"})')
            lcx = lqx = None
    return calls


def shape_path(el):
    tag = strip_ns(el.tag)
    g = lambda k, d=0.0: float(el.get(k, d) or d)  # noqa: E731
    if tag == 'path':
        return path_calls(el.get('d', ''))
    if tag == 'rect':
        x, y, w, h = g('x'), g('y'), g('width'), g('height')
        rx = g('rx', el.get('ry', 0) or 0)
        ry = g('ry', rx)
        if rx or ry:
            return [f'addRRect(RRect.fromRectXY(Rect.fromLTWH({fmt(x)}, {fmt(y)}, {fmt(w)}, {fmt(h)}), {fmt(rx)}, {fmt(ry)}))']
        return [f'addRect(Rect.fromLTWH({fmt(x)}, {fmt(y)}, {fmt(w)}, {fmt(h)}))']
    if tag == 'circle':
        cx, cy, r = g('cx'), g('cy'), g('r')
        return [f'addOval(Rect.fromCircle(center: Offset({fmt(cx)}, {fmt(cy)}), radius: {fmt(r)}))']
    if tag == 'ellipse':
        cx, cy, rx, ry = g('cx'), g('cy'), g('rx'), g('ry')
        return [f'addOval(Rect.fromCenter(center: Offset({fmt(cx)}, {fmt(cy)}), width: {fmt(2 * rx)}, height: {fmt(2 * ry)}))']
    if tag in ('polygon', 'polyline'):
        pts = [float(v) for v in re.findall(r'-?[\d.]+(?:e-?\d+)?', el.get('points', ''))]
        calls = [f'moveTo({fmt(pts[0])}, {fmt(pts[1])})']
        calls += [f'lineTo({fmt(pts[k])}, {fmt(pts[k + 1])})' for k in range(2, len(pts) - 1, 2)]
        if tag == 'polygon':
            calls.append('close()')
        return calls
    if tag == 'line':
        return [f'moveTo({fmt(g("x1"))}, {fmt(g("y1"))})', f'lineTo({fmt(g("x2"))}, {fmt(g("y2"))})']
    return None


# ----------------------------------------------------------------------------
# Gradients
# ----------------------------------------------------------------------------
def collect_gradients(root):
    grads = {}
    for el in root.iter():
        tag = strip_ns(el.tag)
        if tag not in ('linearGradient', 'radialGradient'):
            continue
        stops = []
        for s in el:
            if strip_ns(s.tag) != 'stop':
                continue
            st = style_of(s, {})
            color = parse_color(s.get('stop-color') or st.get('stop-color') or '#000')
            op = float(s.get('stop-opacity', 1))
            off = s.get('offset', '0')
            off = float(off[:-1]) / 100 if off.endswith('%') else float(off)
            stops.append((argb(color or '000000', op), off))
        t = parse_transform(el.get('gradientTransform'))
        grads[el.get('id')] = {'type': tag, 'el': el, 'stops': stops, 't': t}
    return grads


def gradient_code(grad, alpha):
    el, t = grad['el'], grad['t']
    colors = ', '.join(f'Color({c})' if alpha >= 0.999 else f'Color({c}).withValues(alpha: {fmt(alpha)})'
                       for c, _ in grad['stops'])
    stops = ', '.join(fmt(o) for _, o in grad['stops'])
    if grad['type'] == 'linearGradient':
        x1, y1 = float(el.get('x1', 0)), float(el.get('y1', 0))
        x2, y2 = float(el.get('x2', 1)), float(el.get('y2', 0))
        p1 = (t[0] * x1 + t[2] * y1 + t[4], t[1] * x1 + t[3] * y1 + t[5])
        p2 = (t[0] * x2 + t[2] * y2 + t[4], t[1] * x2 + t[3] * y2 + t[5])
        return (f'Gradient.linear(Offset({fmt(p1[0])}, {fmt(p1[1])}), Offset({fmt(p2[0])}, {fmt(p2[1])}), '
                f'[{colors}], [{stops}])')
    cx, cy, r = float(el.get('cx', 0)), float(el.get('cy', 0)), float(el.get('r', 1))
    c = (t[0] * cx + t[2] * cy + t[4], t[1] * cx + t[3] * cy + t[5])
    rr = r * math.sqrt(abs(t[0] * t[3] - t[1] * t[2])) if t != IDENTITY else r
    return f'Gradient.radial(Offset({fmt(c[0])}, {fmt(c[1])}), {fmt(rr)}, [{colors}], [{stops}])'


# ----------------------------------------------------------------------------
# SVG -> shapes
# ----------------------------------------------------------------------------
def convert(path):
    tree = ET.parse(path)
    root = tree.getroot()
    vb = root.get('viewBox')
    if vb:
        _, _, w, h = [float(v) for v in vb.replace(',', ' ').split()]
    else:
        w, h = float(root.get('width', 0)), float(root.get('height', 0))
    grads = collect_gradients(root)
    content = root
    # Figma MCP exports wrap the layer in the page/frame: keep only the map frame.
    for el in root.iter():
        if (el.get('id') or '').startswith('Nour-carte'):
            content = el
            break
    shapes = []

    def walk(el, st, mtx):
        tag = strip_ns(el.tag)
        if tag in ('defs', 'clipPath', 'mask', 'linearGradient', 'radialGradient', 'title', 'desc', 'filter'):
            return
        if tag in ('mask', 'filter') or el.get('mask') or el.get('filter'):
            warnings.append(f'{os.path.basename(path)}: masks/filters are ignored')
        st = style_of(el, st)
        mtx = mat_mul(mtx, parse_transform(el.get('transform')))
        calls = shape_path(el)
        if calls is not None:
            emit(calls, st, mtx)
            return
        for child in el:
            walk(child, st, mtx)

    def emit(calls, st, mtx):
        fill = st.get('fill', '#000000')
        alpha = st.get('opacity', 1.0)
        evenodd = st.get('fill-rule') == 'evenodd'
        if fill and fill != 'none':
            fa = alpha * float(st.get('fill-opacity', 1))
            m = re.fullmatch(r'url\(#([^)]+)\)', fill)
            if m and m.group(1) in grads:
                shapes.append({'calls': calls, 'mtx': mtx, 'evenodd': evenodd, 'color': '0xFF000000',
                               'shader': gradient_code(grads[m.group(1)], fa)})
            elif not m:
                rgb = parse_color(fill)
                if rgb:
                    shapes.append({'calls': calls, 'mtx': mtx, 'evenodd': evenodd, 'color': argb(rgb, fa)})
        stroke = st.get('stroke')
        if stroke and stroke != 'none' and not stroke.startswith('url('):
            rgb = parse_color(stroke)
            if rgb:
                sa = alpha * float(st.get('stroke-opacity', 1))
                shapes.append({'calls': calls, 'mtx': mtx, 'evenodd': False, 'color': argb(rgb, sa),
                               'stroke': float(st.get('stroke-width', 1)),
                               'cap': st.get('stroke-linecap', 'butt'), 'join': st.get('stroke-linejoin', 'miter')})

    walk(content, {}, list(IDENTITY))
    return w, h, shapes


def camel(key):
    return ''.join(p[:1].upper() + p[1:] for p in key.split('_'))


def lower_camel(key):
    c = camel(key)
    return c[:1].lower() + c[1:]


def dart_shape(s):
    path = 'Path()' + (('..fillType = PathFillType.evenOdd') if s['evenodd'] else '')
    path += ''.join(f'\n        ..{c}' for c in s['calls'])
    if s['mtx'] != IDENTITY:
        path = f'_t({path},\n        [{", ".join(fmt(v) for v in s["mtx"])}])'
    args = [s['color'], path]
    named = []
    if s.get('shader'):
        named.append(f'shader: {s["shader"]}')
    if s.get('stroke') is not None:
        named.append(f'strokeWidth: {fmt(s["stroke"])}')
        if s['cap'] != 'butt':
            named.append(f'cap: StrokeCap.{s["cap"]}')
        if s['join'] != 'miter':
            named.append(f'join: StrokeJoin.{s["join"]}')
    return f'    UIMapShape(\n      {args[0]},\n      {args[1]},' + ''.join(f'\n      {n},' for n in named) + '\n    ),'


def main():
    files = sorted(f for f in os.listdir(SVG_DIR) if f.endswith('.svg'))
    arts = []
    for f in files:
        key = f[:-4]
        if not re.fullmatch(r'[a-z][a-z0-9_]*', key):
            sys.exit(f'{f}: file names must be snake_case keywords (e.g. village.svg)')
        w, h, shapes = convert(os.path.join(SVG_DIR, f))
        if not shapes:
            warnings.append(f'{f}: no drawable shape found')
        arts.append((key, w, h, shapes))

    out = ['// GENERATED by tool/quiz_map/gen_map_arts.py from tool/quiz_map/svg/*.svg.',
           '// Do not edit by hand: replace the SVG and run `make gen-map-arts`.',
           '// ignore_for_file: prefer_const_constructors, lines_longer_than_80_chars, unused_element',
           '',
           "import 'dart:typed_data';",
           "import 'dart:ui';",
           '',
           "import 'ui_map_art.dart';",
           '',
           '/// All map arts, by keyword (the `k` of a map scene layer).',
           'abstract final class UIMapArts {']
    for key, w, h, _ in arts:
        out.append(f'  /// `{key}` ({fmt(w)} × {fmt(h)})')
        out.append(f"  static final UIMapArt {lower_camel(key)} = UIMapArt(key: '{key}', width: {fmt(w)}, "
                   f'height: {fmt(h)}, build: _{lower_camel(key)});')
    out.append('')
    out.append('  /// Keyword -> art. Unknown keywords are skipped by the map (forward compatible).')
    out.append('  static final Map<String, UIMapArt> byKey = {')
    for key, *_ in arts:
        out.append(f"    '{key}': UIMapArts.{lower_camel(key)},")
    out.append('  };')
    out.append('}')
    out.append('')
    out.append('Path _t(Path p, List<double> m) => p.transform(Float64List.fromList(')
    out.append('    [m[0], m[1], 0, 0, m[2], m[3], 0, 0, 0, 0, 1, 0, m[4], m[5], 0, 1]));')
    for key, w, h, shapes in arts:
        out.append('')
        out.append(f'List<UIMapShape> _{lower_camel(key)}() => [')
        out.extend(dart_shape(s) for s in shapes)
        out.append('    ];')
    out.append('')
    out.append('// ---------------------------------------------------------------------------')
    out.append('// One widget per art, e.g. `UIMapTree(width: 80)`.')
    out.append('// ---------------------------------------------------------------------------')
    for key, *_ in arts:
        out.append('')
        out.append(f'class UIMap{camel(key)} extends UIMapArtWidget {{')
        out.append(f'  const UIMap{camel(key)}({{super.key, super.width, super.height, super.flipX}});')
        out.append('')
        out.append('  @override')
        out.append(f'  UIMapArt get art => UIMapArts.{lower_camel(key)};')
        out.append('}')
    with open(OUT, 'w', encoding='utf-8') as fh:
        fh.write('\n'.join(out) + '\n')
    for wmsg in sorted(set(warnings)):
        print(f'warning: {wmsg}', file=sys.stderr)
    print(f'{len(arts)} arts -> {os.path.relpath(OUT, os.getcwd())}')


if __name__ == '__main__':
    main()
