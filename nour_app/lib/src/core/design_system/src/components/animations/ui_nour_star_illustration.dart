import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:nour/src/core/design_system/design_system.dart';

/// Nour's emblem — a faceted ivory 8-point star in a glossy gold frame,
/// floating over an organic, raised forest-green seal — drawn as vectors so it
/// stays crisp at any size.
///
/// Animated: the star spins into place, then the emblem floats while a slow
/// moving light plays over the facets, a gleam sweeps the star, flares
/// twinkle on its tips (spilling gold light on the seal) and two comets orbit
/// the seal's inner ring.
///
/// Honors the OS "reduce motion" setting (static, fully lit frame).
class UINourStarIllustration extends HookWidget {
  const UINourStarIllustration({super.key, this.size = 300, this.animate = true});

  /// Side of the square the emblem is painted in. The ambient glow spills a
  /// little outside of it.
  final double size;
  final bool animate;

  @override
  Widget build(BuildContext context) {
    final playing = animate && !MediaQuery.disableAnimationsOf(context);
    final loop = useAnimationController(duration: const Duration(seconds: 10));
    final intro = useAnimationController(duration: const Duration(milliseconds: 1600));

    useEffect(() {
      if (playing) {
        intro.forward();
        loop.repeat();
      } else {
        intro.value = 1;
        loop.value = 0;
      }
      return null;
    }, [playing]);

    return RepaintBoundary(
      child: SizedBox.square(
        dimension: size,
        child: AnimatedBuilder(
          animation: Listenable.merge([loop, intro]),
          builder: (context, _) => CustomPaint(
            painter: _NourStarPainter(t: loop.value, intro: intro.value),
          ),
        ),
      ),
    );
  }
}

/// Artwork palette, sampled from the reference illustration. These are
/// illustration shades (lit / shaded faces of 3D materials), not UI colours,
/// so they live here rather than in [UIColorsToken].
abstract final class _Palette {
  // Gold frame — warm amber metal.
  static const goldSpecular = Color(0xffFFF1C9);
  static const goldHighlight = Color(0xffFFDB83);
  static const goldVivid = Color(0xffFABF30);
  static const gold = Color(0xffDDA33B);
  static const goldShade = Color(0xffC98B2A);
  static const goldDeep = Color(0xff99530E);
  static const goldBurnt = Color(0xff5E3208);

  // Ivory star face — peachy cream.
  static const ivoryLight = Color(0xffFEF3E1);
  static const ivory = Color(0xffF6E2C4);
  static const ivoryMid = Color(0xffEDD5B1);
  static const ivoryShade = Color(0xffDFC49B);

  // Seal — deep forest green.
  static const greenRim = Color(0xff31604B);
  static const greenLit = Color(0xff2A5A46);
  static const green = Color(0xff164232);
  static const greenMid = Color(0xff0F3023);
  static const greenDark = Color(0xff06231A);
  static const greenDeep = Color(0xff03160D);
}

class _NourStarPainter extends CustomPainter {
  _NourStarPainter({required this.t, required this.intro});

  /// Position in the 10 s loop, 0..1. Every periodic effect uses a whole
  /// number of cycles per loop so the wrap-around is seamless.
  final double t;

  /// Entrance progress, 0..1.
  final double intro;

  static const double _tau = math.pi * 2;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    final center = size.center(Offset.zero);

    final introIn = Curves.easeOutCubic.transform(intro);
    final breathe = math.sin(_tau * t * 2); // -1..1, twice per loop
    final hover = (math.sin(_tau * t * 2 - 0.9) + 1) / 2; // 0..1, star lift

    // Light comes from the top-left and drifts a little, so facets shimmer.
    final lightAngle = -2.2 + 0.38 * math.sin(_tau * t);
    final light = _Light(lightAngle, elevation: 0.85);

    // Flares alternate between the upper-right and lower-left tips.
    final wave = math.sin(_tau * t * 3);
    final flareA = math.pow(math.max(0, wave), 6).toDouble() * introIn;
    final flareB = math.pow(math.max(0, -wave), 6).toDouble() * introIn;

    _paintAmbientGlow(canvas, center, s, introIn, breathe);

    final c = center + Offset(0, breathe * s * 0.010);
    final badgeR = s * 0.42 * (0.8 + 0.2 * introIn);

    final starScale = 0.3 + 0.7 * Curves.easeOutBack.transform(intro);
    final starRot = -(1 - introIn) * math.pi / 2;
    final ro = badgeR * 0.8 * starScale;
    // The star sits a touch up-left of the seal's centre, towards the light,
    // which sells the depth between the two layers.
    final starC = c + Offset(-badgeR * 0.03, -badgeR * 0.035 - hover * s * 0.009);
    final star = _StarGeometry(starC, ro, starRot);

    _paintSeal(canvas, c, badgeR, introIn, star, flareA, flareB, breathe);
    _paintStar(canvas, star, hover, introIn, breathe, light, flareA, flareB);
  }

  // ── Ambient glow ───────────────────────────────────────────────────────

  void _paintAmbientGlow(Canvas canvas, Offset c, double s, double introIn, double breathe) {
    final pulse = 0.85 + 0.15 * breathe;
    final r = s * 0.62;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = ui.Gradient.radial(c, r, [
          _Palette.goldVivid.withValues(alpha: 0.2 * pulse * introIn),
          _Palette.gold.withValues(alpha: 0.05 * introIn),
          _Palette.gold.withValues(alpha: 0),
        ], [0, 0.5, 1]),
    );
  }

  // ── Forest-green seal ──────────────────────────────────────────────────

  /// Organic, wax-seal-like outline: a few out-of-phase harmonics give
  /// rounded lobes of uneven size.
  static double _sealRadius(double th) =>
      1 + 0.034 * math.cos(9 * th + 0.6) + 0.02 * math.cos(5 * th + 2.1) + 0.012 * math.cos(14 * th + 1.3);

  Path _sealPath(Offset c, double r) {
    const steps = 288;
    final path = Path();
    for (var i = 0; i <= steps; i++) {
      final th = _tau * i / steps;
      final rr = r * _sealRadius(th);
      final p = c + Offset(math.cos(th) * rr, math.sin(th) * rr);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  void _paintSeal(
    Canvas canvas,
    Offset c,
    double r,
    double introIn,
    _StarGeometry star,
    double flareA,
    double flareB,
    double breathe,
  ) {
    final seal = _sealPath(c, r);

    // Cast shadow under the slab.
    canvas.drawPath(
      seal.shift(Offset(r * 0.02, r * 0.1)),
      Paint()
        ..color = UIColorsToken.black.withValues(alpha: 0.7 * introIn)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
    );

    // Thickness: the slab's edge seen from slightly above.
    canvas.drawPath(seal.shift(Offset(0, r * 0.05)), Paint()..color = _Palette.greenDeep);

    // Raised rim: lit at the top-left, falling into shadow bottom-right.
    canvas.drawPath(
      seal,
      Paint()
        ..shader = ui.Gradient.linear(
          c + Offset(-r * 0.55, -r * 0.85),
          c + Offset(r * 0.55, r * 0.85),
          [_Palette.greenRim, _Palette.green, _Palette.greenDark],
          [0, 0.4, 1],
        ),
    );

    // Recessed face inside the rim.
    final face = _sealPath(c, r * 0.93);
    canvas.drawPath(
      face,
      Paint()
        ..shader = ui.Gradient.radial(
          c + Offset(-r * 0.25, -r * 0.4),
          r * 1.25,
          [_Palette.greenLit, _Palette.greenMid, _Palette.greenDark],
          [0, 0.5, 1],
        ),
    );
    // Soft step between rim and face.
    canvas.drawPath(
      face,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.03
        ..color = UIColorsToken.black.withValues(alpha: 0.22)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.025),
    );

    // Specular line along the top edge of the rim.
    canvas.drawPath(
      seal,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.012
        ..shader = ui.Gradient.linear(
          c - Offset(r * 0.3, r),
          c + Offset(r * 0.3, r * 0.6),
          [const Color(0xff7FA893).withValues(alpha: 0.45), _Palette.greenRim.withValues(alpha: 0)],
          [0, 0.6],
        ),
    );

    // Gold light from the star spilling onto the seal, brightest under the
    // flaring tip.
    canvas.save();
    canvas.clipPath(seal);
    final baseSpill = (0.3 + 0.08 * breathe) * introIn;
    for (final (tip, flare) in [(star.outer[2], flareA), (star.outer[10], flareB)]) {
      final k = (baseSpill + 0.55 * flare).clamp(0.0, 1.0);
      final spillR = r * 0.5;
      canvas.drawCircle(
        tip,
        spillR,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(tip, spillR, [
            _Palette.goldVivid.withValues(alpha: 0.45 * k),
            _Palette.goldShade.withValues(alpha: 0.12 * k),
            _Palette.goldShade.withValues(alpha: 0),
          ], [0, 0.45, 1]),
      );
    }
    canvas.restore();

    // Engraved gold ring.
    final ringR = r * 0.8;
    final ring = _sealPath(c, ringR);
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.007
        ..color = _Palette.goldVivid.withValues(alpha: 0.32 * introIn),
    );

    // Two comets of light orbiting the ring.
    final bounds = Rect.fromCircle(center: c, radius: r * 1.1);
    final transparent = _Palette.goldHighlight.withValues(alpha: 0);
    final comet = SweepGradient(
      colors: [
        transparent,
        _Palette.goldHighlight,
        transparent,
        transparent,
        _Palette.goldHighlight,
        transparent,
        transparent,
      ],
      stops: const [0.0, 0.16, 0.165, 0.5, 0.66, 0.665, 1.0],
      transform: GradientRotation(_tau * t),
    ).createShader(bounds);
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.03
        ..shader = comet
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.02),
    );
    canvas.drawPath(
      ring,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.01
        ..shader = comet,
    );

    // Gold beads on the ring, between the star tips.
    for (var k = 0; k < 8; k++) {
      final th = -math.pi / 2 + math.pi / 8 + k * math.pi / 4;
      final rr = ringR * _sealRadius(th);
      final p = c + Offset(math.cos(th) * rr, math.sin(th) * rr);
      final twinkle = (math.sin(_tau * (t * 3 + k / 8)) + 1) / 2;
      final alpha = (0.3 + 0.7 * twinkle) * introIn;
      canvas.drawCircle(
        p,
        r * 0.03,
        Paint()
          ..color = _Palette.goldVivid.withValues(alpha: 0.35 * alpha)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.02),
      );
      canvas.drawCircle(p, r * 0.011, Paint()..color = _Palette.goldHighlight.withValues(alpha: alpha));
    }
  }

  // ── Star ───────────────────────────────────────────────────────────────

  void _paintStar(
    Canvas canvas,
    _StarGeometry star,
    double hover,
    double introIn,
    double breathe,
    _Light light,
    double flareA,
    double flareB,
  ) {
    final c = star.center;
    final ro = star.ro;
    final outer = star.outer;
    final ridge = star.ridge;
    final inner = star.inner;
    final outerPath = _polygon(outer);
    final n = outer.length;

    // Shadow on the seal; it softens and drifts as the star lifts.
    canvas.drawPath(
      outerPath.shift(Offset(ro * (0.05 + 0.02 * hover), ro * (0.1 + 0.05 * hover))),
      Paint()
        ..color = UIColorsToken.black.withValues(alpha: (0.78 - 0.15 * hover) * introIn)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, ro * (0.05 + 0.04 * hover)),
    );

    // Warm aura hugging the frame.
    canvas.drawPath(
      outerPath,
      Paint()
        ..color = _Palette.goldVivid.withValues(alpha: (0.38 + 0.12 * breathe) * introIn)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, ro * 0.12),
    );

    // Gold frame: a ridge per edge, the outer slope facing out, the inner one
    // facing in, each lit by how much it faces the light.
    canvas.drawPath(outerPath, Paint()..color = _Palette.gold);
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final lit = _dot(star.outward[i], light.flat);
      _fillQuad(canvas, [outer[i], outer[j], ridge[j], ridge[i]], _goldAt(0.25 + 0.75 * (lit + 1) / 2));
      _fillQuad(canvas, [ridge[i], ridge[j], inner[j], inner[i]], _goldAt(0.05 + 0.7 * (1 - lit) / 2));
    }
    // Glossy edge: a bright lip on the edges that face the light.
    for (var i = 0; i < n; i++) {
      final lit = _dot(star.outward[i], light.flat);
      if (lit <= 0) continue;
      canvas.drawLine(
        outer[i],
        outer[(i + 1) % n],
        Paint()
          ..strokeWidth = ro * 0.012
          ..strokeCap = StrokeCap.round
          ..color = _Palette.goldSpecular.withValues(alpha: 0.85 * lit),
      );
    }
    canvas.drawPath(
      _polygon(ridge),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ro * 0.006
        ..color = _Palette.goldHighlight.withValues(alpha: 0.6),
    );

    // Ivory faceted face: a low pyramid, ridges to the tips, valleys to the
    // notches.
    final innerPath = _polygon(inner);
    canvas.drawPath(innerPath, Paint()..color = _Palette.ivory);
    final h = ro * 0.4;
    final shades = <double>[];
    for (var i = 0; i < n; i++) {
      final p = inner[i] - c;
      final q = inner[(i + 1) % n] - c;
      var nx = h * (q.dy - p.dy);
      var ny = h * (p.dx - q.dx);
      var nz = p.dx * q.dy - p.dy * q.dx;
      if (nz < 0) {
        nx = -nx;
        ny = -ny;
        nz = -nz;
      }
      final len = math.sqrt(nx * nx + ny * ny + nz * nz);
      shades.add((nx * light.x + ny * light.y + nz * light.z) / len);
    }
    final lo = shades.reduce(math.min);
    final hi = shades.reduce(math.max);
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final v = hi - lo < 1e-6 ? 0.5 : (shades[i] - lo) / (hi - lo);
      final color = _ivoryAt(0.12 + 0.88 * v);
      final edgeMid = (inner[i] + inner[j]) / 2;
      final paint = Paint()
        ..shader = ui.Gradient.linear(c, edgeMid, [Color.lerp(color, _Palette.ivoryLight, 0.4)!, color]);
      final facet = _polygon([c, inner[i], inner[j]]);
      canvas.drawPath(facet, paint);
      canvas.drawPath(
        facet,
        paint
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.6,
      );
    }
    for (var i = 0; i < n; i++) {
      final isTip = i.isEven;
      canvas.drawLine(
        c,
        inner[i],
        Paint()
          ..strokeWidth = ro * (isTip ? 0.008 : 0.005)
          ..strokeCap = StrokeCap.round
          ..color = isTip
              ? UIColorsToken.white.withValues(alpha: 0.55)
              : _Palette.ivoryShade.withValues(alpha: 0.4),
      );
    }
    // Inner frame edge: a thin burnt-gold shadow line.
    canvas.drawPath(
      innerPath,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = ro * 0.014
        ..color = _Palette.goldBurnt.withValues(alpha: 0.45),
    );

    // Gleam sweeping across the star twice per loop.
    final sweep = (t * 2) % 1.0;
    if (sweep < 0.4) {
      final u = -0.25 + sweep / 0.4 * 1.5;
      final band = Rect.fromCircle(center: c, radius: ro);
      canvas.save();
      canvas.clipPath(outerPath);
      canvas.drawRect(
        band,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              UIColorsToken.white.withValues(alpha: 0),
              UIColorsToken.white.withValues(alpha: 0.3),
              UIColorsToken.white.withValues(alpha: 0),
            ],
            stops: [
              (u - 0.12).clamp(0.0, 1.0),
              u.clamp(0.0, 1.0),
              (u + 0.12).clamp(0.0, 1.0),
            ],
          ).createShader(band),
      );
      canvas.restore();
    }

    // Soft glint at the apex.
    canvas.drawCircle(
      c,
      ro * 0.08,
      Paint()
        ..color = UIColorsToken.white.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, ro * 0.06),
    );

    _paintFlare(canvas, outer[2], ro * 0.42, flareA, t);
    _paintFlare(canvas, outer[10], ro * 0.32, flareB, t);
  }

  void _paintFlare(Canvas canvas, Offset p, double size, double k, double spin) {
    if (k <= 0.01) return;
    canvas.drawCircle(
      p,
      size * 0.5,
      Paint()
        ..color = _Palette.goldVivid.withValues(alpha: 0.55 * k)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, size * 0.3),
    );
    final rays = Paint()..color = _Palette.goldSpecular.withValues(alpha: 0.95 * k);
    final base = spin * math.pi / 2;
    for (var i = 0; i < 4; i++) {
      final a = base + i * math.pi / 4;
      final len = i.isEven ? size : size * 0.45;
      canvas.drawPath(_ray(p, a, len * (0.7 + 0.3 * k), size * 0.05), rays);
    }
    canvas.drawCircle(p, size * 0.06, Paint()..color = UIColorsToken.white.withValues(alpha: k));
  }

  // ── Helpers ────────────────────────────────────────────────────────────

  /// Slim double-ended spike through [c] along [angle].
  Path _ray(Offset c, double angle, double len, double width) {
    final d = Offset(math.cos(angle), math.sin(angle));
    final n = Offset(-d.dy, d.dx);
    final a = c + d * len;
    final b = c - d * len;
    return Path()
      ..moveTo(a.dx, a.dy)
      ..lineTo(c.dx + n.dx * width, c.dy + n.dy * width)
      ..lineTo(b.dx, b.dy)
      ..lineTo(c.dx - n.dx * width, c.dy - n.dy * width)
      ..close();
  }

  Path _polygon(List<Offset> pts) {
    final path = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }

  /// Fills [pts] and strokes it in the same colour, so neighbouring facets
  /// never show an anti-aliasing seam.
  void _fillQuad(Canvas canvas, List<Offset> pts, Color color) {
    final path = _polygon(pts);
    final paint = Paint()..color = color;
    canvas.drawPath(path, paint);
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.6,
    );
  }

  static double _dot(Offset a, Offset b) => a.dx * b.dx + a.dy * b.dy;

  static Color _ramp(List<Color> colors, double v) {
    final x = v.clamp(0.0, 1.0) * (colors.length - 1);
    final i = x.floor().clamp(0, colors.length - 2);
    return Color.lerp(colors[i], colors[i + 1], x - i)!;
  }

  static const _goldRamp = [
    _Palette.goldBurnt,
    _Palette.goldDeep,
    _Palette.goldShade,
    _Palette.gold,
    _Palette.goldVivid,
    _Palette.goldHighlight,
  ];
  static const _ivoryRamp = [_Palette.ivoryShade, _Palette.ivoryMid, _Palette.ivory, _Palette.ivoryLight];

  Color _goldAt(double v) => _ramp(_goldRamp, v);
  Color _ivoryAt(double v) => _ramp(_ivoryRamp, v);

  @override
  bool shouldRepaint(_NourStarPainter old) => old.t != t || old.intro != intro;
}

/// Vertices of the framed 8-point star: [outer] silhouette, the gold frame's
/// [ridge] line and the [inner] edge of the ivory face (16 points each, tips
/// at even indices, starting at the top), plus each edge's outward normal.
class _StarGeometry {
  factory _StarGeometry(Offset center, double ro, double rot) {
    final outer = List.generate(16, (i) {
      final a = -math.pi / 2 + rot + i * math.pi / 8;
      final r = i.isEven ? ro : ro * 0.74;
      return center + Offset(math.cos(a) * r, math.sin(a) * r);
    });
    final frame = ro * 0.095;
    final outward = List.generate(16, (i) {
      final a = outer[i];
      final b = outer[(i + 1) % 16];
      final e = (b - a) / (b - a).distance;
      final normal = Offset(e.dy, -e.dx);
      return _NourStarPainter._dot(normal, (a + b) / 2 - center) > 0 ? normal : -normal;
    });
    return _StarGeometry._(
      center,
      ro,
      outer,
      _inset(outer, outward, frame * 0.46),
      _inset(outer, outward, frame),
      outward,
    );
  }

  const _StarGeometry._(this.center, this.ro, this.outer, this.ridge, this.inner, this.outward);

  final Offset center;
  final double ro;
  final List<Offset> outer;
  final List<Offset> ridge;
  final List<Offset> inner;
  final List<Offset> outward;

  /// Moves every edge [d] inward and intersects neighbours (miter joins).
  static List<Offset> _inset(List<Offset> v, List<Offset> outward, double d) {
    final n = v.length;
    final points = [for (var i = 0; i < n; i++) v[i] - outward[i] * d];
    final dirs = [
      for (var i = 0; i < n; i++) (v[(i + 1) % n] - v[i]) / (v[(i + 1) % n] - v[i]).distance,
    ];
    return List.generate(n, (i) {
      final prev = (i - 1 + n) % n;
      return _intersect(points[prev], dirs[prev], points[i], dirs[i]);
    });
  }

  static Offset _intersect(Offset p1, Offset d1, Offset p2, Offset d2) {
    final denom = d1.dx * d2.dy - d1.dy * d2.dx;
    if (denom.abs() < 1e-9) return p2;
    final diff = p2 - p1;
    final k = (diff.dx * d2.dy - diff.dy * d2.dx) / denom;
    return p1 + d1 * k;
  }
}

/// Directional light, in screen space (y down, z towards the viewer).
class _Light {
  _Light(double angle, {required double elevation})
      : x = math.cos(angle) * math.cos(elevation),
        y = math.sin(angle) * math.cos(elevation),
        z = math.sin(elevation),
        flat = Offset(math.cos(angle), math.sin(angle));

  final double x;
  final double y;
  final double z;

  /// Light direction projected on the screen plane (unit length).
  final Offset flat;
}
