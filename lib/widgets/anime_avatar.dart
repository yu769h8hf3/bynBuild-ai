import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../models.dart';

class AnimeAvatar extends StatefulWidget {
  final AnimeCharacterConfig config;
  final AnimeEmotion emotion;
  final double size;
  final bool showNameBadge;

  const AnimeAvatar({
    super.key,
    required this.config,
    this.emotion = AnimeEmotion.neutral,
    this.size = 240,
    this.showNameBadge = true,
  });

  @override
  State<AnimeAvatar> createState() => _AnimeAvatarState();
}

class _AnimeAvatarState extends State<AnimeAvatar>
    with TickerProviderStateMixin {
  late final AnimationController _idleController;
  late final AnimationController _talkController;
  late final AnimationController _blinkController;

  @override
  void initState() {
    super.initState();
    _idleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    )..repeat();

    _talkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    )..repeat(reverse: true);

    _blinkController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4200),
    )..repeat();
  }

  @override
  void dispose() {
    _idleController.dispose();
    _talkController.dispose();
    _blinkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final statusLabel = switch (widget.emotion) {
      AnimeEmotion.listening => 'يستمع إليك...',
      AnimeEmotion.thinking => 'يفكر...',
      AnimeEmotion.speaking => 'يتحدث الآن',
      AnimeEmotion.happy => 'سعيد بمساعدتك!',
      AnimeEmotion.neutral => 'جاهز',
    };

    final auraColor = switch (widget.emotion) {
      AnimeEmotion.listening => const Color(0xFF22D3EE),
      AnimeEmotion.thinking => const Color(0xFFF59E0B),
      AnimeEmotion.speaking => widget.config.accentColor,
      AnimeEmotion.happy => const Color(0xFF34D399),
      AnimeEmotion.neutral => widget.config.hairColor,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: widget.size,
          height: widget.size,
          child: AnimatedBuilder(
            animation: Listenable.merge(
              [_idleController, _talkController, _blinkController],
            ),
            builder: (context, _) {
              final t = _idleController.value;
              final bobY = math.sin(t * 2 * math.pi) * (widget.size * 0.022);
              final talkAmount = widget.emotion == AnimeEmotion.speaking
                  ? _talkController.value
                  : 0.0;
              final b = _blinkController.value;
              final blink = (b > 0.94 && b < 0.985)
                  ? math.sin(((b - 0.94) / 0.045) * math.pi)
                  : 0.0;

              return CustomPaint(
                painter: _AnimePainter(
                  config: widget.config,
                  emotion: widget.emotion,
                  phase: t,
                  bobY: bobY,
                  talkAmount: talkAmount,
                  blinkAmount: blink,
                  auraColor: auraColor,
                ),
              );
            },
          ),
        ),
        if (widget.showNameBadge) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: auraColor.withOpacity(0.16),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: auraColor.withOpacity(0.5)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: auraColor,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(color: auraColor.withOpacity(0.7), blurRadius: 8),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${widget.config.name} • $statusLabel',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _AnimePainter extends CustomPainter {
  final AnimeCharacterConfig config;
  final AnimeEmotion emotion;
  final double phase;
  final double bobY;
  final double talkAmount;
  final double blinkAmount;
  final Color auraColor;

  _AnimePainter({
    required this.config,
    required this.emotion,
    required this.phase,
    required this.bobY,
    required this.talkAmount,
    required this.blinkAmount,
    required this.auraColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;

    // 1. Background glowing aura
    final auraRadius = w * (0.42 + math.sin(phase * 2 * math.pi) * 0.025);
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          auraColor.withOpacity(emotion == AnimeEmotion.neutral ? 0.25 : 0.42),
          auraColor.withOpacity(0.08),
          Colors.transparent,
        ],
        stops: const [0.3, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: auraRadius * 1.15));
    canvas.drawCircle(Offset(cx, cy), auraRadius * 1.15, auraPaint);

    // 2. Listening wave rings or speaking equalizer ring
    if (emotion == AnimeEmotion.listening || emotion == AnimeEmotion.speaking) {
      final ringPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.2
        ..color = auraColor.withOpacity(0.45);
      for (int i = 0; i < 2; i++) {
        final p = (phase + i * 0.5) % 1.0;
        final r = w * (0.36 + p * 0.14);
        ringPaint.color = auraColor.withOpacity((1.0 - p) * 0.55);
        canvas.drawCircle(Offset(cx, cy), r, ringPaint);
      }
    }

    canvas.save();
    canvas.translate(0, bobY);

    final hair = config.hairColor;
    final hairDark = HSLColor.fromColor(hair)
        .withLightness((HSLColor.fromColor(hair).lightness - 0.16).clamp(0.05, 0.9))
        .toColor();
    final hairLight = HSLColor.fromColor(hair)
        .withLightness((HSLColor.fromColor(hair).lightness + 0.18).clamp(0.1, 0.95))
        .toColor();
    final skin = config.skinColor;
    final skinShadow = HSLColor.fromColor(skin)
        .withLightness((HSLColor.fromColor(skin).lightness - 0.08).clamp(0.1, 0.95))
        .toColor();

    // 3. Back hair
    final backHairPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [hair, hairDark],
      ).createShader(Rect.fromLTWH(0, h * 0.1, w, h * 0.8));

    if (config.isLongHair) {
      final backPath = Path()
        ..moveTo(cx - w * 0.25, cy - h * 0.08)
        ..quadraticBezierTo(cx - w * 0.34, cy + h * 0.18, cx - w * 0.28, cy + h * 0.38)
        ..quadraticBezierTo(cx, cy + h * 0.45, cx + w * 0.28, cy + h * 0.38)
        ..quadraticBezierTo(cx + w * 0.34, cy + h * 0.18, cx + w * 0.25, cy - h * 0.08)
        ..arcToPoint(
          Offset(cx - w * 0.25, cy - h * 0.08),
          radius: Radius.circular(w * 0.28),
          clockwise: false,
        )
        ..close();
      canvas.drawPath(backPath, backHairPaint);
    } else {
      final shortPath = Path()
        ..addOval(Rect.fromCenter(
          center: Offset(cx, cy - h * 0.04),
          width: w * 0.56,
          height: h * 0.54,
        ));
      canvas.drawPath(shortPath, backHairPaint);
    }

    // 4. Shoulders & modern anime jacket/outfit
    final outfitPath = Path()
      ..moveTo(cx - w * 0.26, h * 0.88)
      ..quadraticBezierTo(cx - w * 0.22, h * 0.72, cx - w * 0.08, h * 0.69)
      ..lineTo(cx + w * 0.08, h * 0.69)
      ..quadraticBezierTo(cx + w * 0.22, h * 0.72, cx + w * 0.26, h * 0.88)
      ..quadraticBezierTo(cx, h * 0.94, cx - w * 0.26, h * 0.88)
      ..close();
    final outfitPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [const Color(0xFF1E293B), const Color(0xFF0F172A)],
      ).createShader(Rect.fromLTWH(cx - w * 0.28, h * 0.68, w * 0.56, h * 0.25));
    canvas.drawPath(outfitPath, outfitPaint);

    // Collar accent
    final collarPaint = Paint()
      ..color = config.accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.018
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx - w * 0.07, h * 0.70),
      Offset(cx, h * 0.79),
      collarPaint,
    );
    canvas.drawLine(
      Offset(cx + w * 0.07, h * 0.70),
      Offset(cx, h * 0.79),
      collarPaint,
    );

    // Glowing brooch
    canvas.drawCircle(
      Offset(cx, h * 0.79),
      w * 0.018,
      Paint()..color = config.eyeColor,
    );

    // 5. Neck
    final neckRect = Rect.fromCenter(
      center: Offset(cx, h * 0.675),
      width: w * 0.11,
      height: h * 0.10,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(neckRect, Radius.circular(w * 0.04)),
      Paint()..color = skinShadow,
    );

    // 6. Face shape (soft anime chin)
    final facePath = Path()
      ..moveTo(cx - w * 0.205, cy - h * 0.04)
      ..quadraticBezierTo(cx - w * 0.21, cy + h * 0.11, cx - w * 0.105, cy + h * 0.175)
      ..quadraticBezierTo(cx, cy + h * 0.215, cx + w * 0.105, cy + h * 0.175)
      ..quadraticBezierTo(cx + w * 0.21, cy + h * 0.11, cx + w * 0.205, cy - h * 0.04)
      ..arcToPoint(
        Offset(cx - w * 0.205, cy - h * 0.04),
        radius: Radius.circular(w * 0.22),
        clockwise: false,
      )
      ..close();
    canvas.drawPath(facePath, Paint()..color = skin);
    canvas.drawPath(
      facePath,
      Paint()
        ..color = skinShadow.withOpacity(0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    // 7. Blush cheeks
    final blushOpacity = emotion == AnimeEmotion.happy ? 0.52 : 0.28;
    final blushPaint = Paint()
      ..color = const Color(0xFFFF7A9E).withOpacity(blushOpacity)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx - w * 0.118, cy + h * 0.095),
        width: w * 0.075,
        height: h * 0.032,
      ),
      blushPaint,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(cx + w * 0.118, cy + h * 0.095),
        width: w * 0.075,
        height: h * 0.032,
      ),
      blushPaint,
    );

    // 8. Eyes
    final eyeY = cy + h * 0.028;
    final eyeOffsetX = w * 0.092;
    _drawEye(canvas, Offset(cx - eyeOffsetX, eyeY), w, isLeft: true);
    _drawEye(canvas, Offset(cx + eyeOffsetX, eyeY), w, isLeft: false);

    // 9. Eyebrows
    final browPaint = Paint()
      ..color = hairDark
      ..strokeWidth = w * 0.012
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final browLift = switch (emotion) {
      AnimeEmotion.listening => -h * 0.012,
      AnimeEmotion.happy => -h * 0.008,
      AnimeEmotion.thinking => -h * 0.004,
      _ => 0.0,
    };
    final browTilt = emotion == AnimeEmotion.thinking ? h * 0.01 : 0.0;

    canvas.drawLine(
      Offset(cx - eyeOffsetX - w * 0.04, eyeY - h * 0.068 + browLift),
      Offset(cx - eyeOffsetX + w * 0.04, eyeY - h * 0.072 + browLift + browTilt),
      browPaint,
    );
    canvas.drawLine(
      Offset(cx + eyeOffsetX - w * 0.04, eyeY - h * 0.072 + browLift),
      Offset(cx + eyeOffsetX + w * 0.04, eyeY - h * 0.068 + browLift - browTilt),
      browPaint,
    );

    // 10. Subtle anime nose
    final nosePaint = Paint()
      ..color = skinShadow.withOpacity(0.85)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(
      Offset(cx, cy + h * 0.075),
      Offset(cx - w * 0.008, cy + h * 0.088),
      nosePaint,
    );

    // 11. Expressive Mouth
    _drawMouth(canvas, Offset(cx, cy + h * 0.132), w, h);

    // 12. Front Hair & Bangs
    final frontHairPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [hairLight, hair, hairDark],
        stops: const [0.0, 0.45, 1.0],
      ).createShader(Rect.fromLTWH(cx - w * 0.3, cy - h * 0.34, w * 0.6, h * 0.45));

    final bangs = Path()
      ..moveTo(cx - w * 0.24, cy - h * 0.06)
      ..quadraticBezierTo(cx - w * 0.26, cy - h * 0.29, cx, cy - h * 0.31)
      ..quadraticBezierTo(cx + w * 0.26, cy - h * 0.29, cx + w * 0.24, cy - h * 0.06)
      ..lineTo(cx + w * 0.18, cy + h * 0.02)
      ..quadraticBezierTo(cx + w * 0.15, cy - h * 0.08, cx + w * 0.11, cy - h * 0.01)
      ..quadraticBezierTo(cx + w * 0.06, cy - h * 0.11, cx + w * 0.02, cy - h * 0.02)
      ..quadraticBezierTo(cx - w * 0.03, cy - h * 0.12, cx - w * 0.08, cy - h * 0.01)
      ..quadraticBezierTo(cx - w * 0.14, cy - h * 0.09, cx - w * 0.18, cy + h * 0.02)
      ..close();
    canvas.drawPath(bangs, frontHairPaint);

    // Side hair locks framing face
    final leftLock = Path()
      ..moveTo(cx - w * 0.23, cy - h * 0.08)
      ..quadraticBezierTo(cx - w * 0.26, cy + h * 0.12, cx - w * 0.18, cy + h * 0.25)
      ..quadraticBezierTo(cx - w * 0.19, cy + h * 0.08, cx - w * 0.175, cy - h * 0.05)
      ..close();
    final rightLock = Path()
      ..moveTo(cx + w * 0.23, cy - h * 0.08)
      ..quadraticBezierTo(cx + w * 0.26, cy + h * 0.12, cx + w * 0.18, cy + h * 0.25)
      ..quadraticBezierTo(cx + w * 0.19, cy + h * 0.08, cx + w * 0.175, cy - h * 0.05)
      ..close();
    canvas.drawPath(leftLock, frontHairPaint);
    canvas.drawPath(rightLock, frontHairPaint);

    // Hair halo highlight
    final highlightPaint = Paint()
      ..color = Colors.white.withOpacity(0.32)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.022
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, cy - h * 0.12),
        width: w * 0.34,
        height: h * 0.22,
      ),
      math.pi * 1.16,
      math.pi * 0.28,
      false,
      highlightPaint,
    );
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, cy - h * 0.12),
        width: w * 0.34,
        height: h * 0.22,
      ),
      math.pi * 1.56,
      math.pi * 0.28,
      false,
      highlightPaint,
    );

    // 13. Cyber Headphones / Accessory in accent color
    final bandPaint = Paint()
      ..color = config.accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.024;
    canvas.drawArc(
      Rect.fromCenter(
        center: Offset(cx, cy - h * 0.02),
        width: w * 0.50,
        height: h * 0.56,
      ),
      math.pi * 1.04,
      math.pi * 0.92,
      false,
      bandPaint,
    );
    final cupPaint = Paint()..color = const Color(0xFF0F172A);
    final cupGlow = Paint()..color = config.accentColor;
    for (final sign in [-1.0, 1.0]) {
      final center = Offset(cx + sign * w * 0.245, cy + h * 0.02);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: w * 0.062, height: h * 0.125),
          Radius.circular(w * 0.03),
        ),
        cupPaint,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: center, width: w * 0.024, height: h * 0.075),
          Radius.circular(w * 0.015),
        ),
        cupGlow,
      );
    }

    canvas.restore();

    // 14. Floating particles for happy / thinking
    if (emotion == AnimeEmotion.thinking) {
      for (int i = 0; i < 3; i++) {
        final angle = phase * 2 * math.pi + i * (2 * math.pi / 3);
        final px = cx + w * 0.34 + math.cos(angle) * w * 0.04;
        final py = cy - h * 0.26 + math.sin(angle) * w * 0.04;
        canvas.drawCircle(
          Offset(px, py),
          w * (0.016 + i * 0.004),
          Paint()..color = const Color(0xFFF59E0B),
        );
      }
    } else if (emotion == AnimeEmotion.happy) {
      _drawSparkle(
        canvas,
        Offset(cx - w * 0.33, cy - h * 0.24 + math.sin(phase * 2 * math.pi) * 5),
        w * 0.04,
        const Color(0xFFFFD166),
      );
      _drawSparkle(
        canvas,
        Offset(cx + w * 0.34, cy - h * 0.16 - math.sin(phase * 2 * math.pi) * 5),
        w * 0.032,
        const Color(0xFF34D399),
      );
    }
  }

  void _drawEye(Canvas canvas, Offset center, double w, {required bool isLeft}) {
    final eyeW = w * 0.095;
    final eyeH = w * 0.105 * (1.0 - blinkAmount * 0.88);

    if (emotion == AnimeEmotion.happy || blinkAmount > 0.72) {
      final smileEye = Paint()
        ..color = const Color(0xFF1E293B)
        ..style = PaintingStyle.stroke
        ..strokeWidth = w * 0.016
        ..strokeCap = StrokeCap.round;
      canvas.drawArc(
        Rect.fromCenter(center: center + Offset(0, eyeW * 0.15), width: eyeW * 0.9, height: eyeW * 0.55),
        math.pi * 1.15,
        math.pi * 0.7,
        false,
        smileEye,
      );
      return;
    }

    // Sclera
    final eyeRect = Rect.fromCenter(center: center, width: eyeW, height: eyeH);
    canvas.drawOval(eyeRect, Paint()..color = Colors.white);

    // Iris
    final irisDark = HSLColor.fromColor(config.eyeColor)
        .withLightness((HSLColor.fromColor(config.eyeColor).lightness - 0.24).clamp(0.05, 0.9))
        .toColor();
    final irisRect = Rect.fromCenter(
      center: center + Offset(0, eyeH * 0.05),
      width: eyeW * 0.76,
      height: eyeH * 0.86,
    );
    canvas.drawOval(
      irisRect,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [irisDark, config.eyeColor, Colors.white.withOpacity(0.9)],
          stops: const [0.0, 0.65, 1.0],
        ).createShader(irisRect),
    );

    // Pupil
    canvas.drawOval(
      Rect.fromCenter(
        center: center + Offset(0, eyeH * 0.06),
        width: eyeW * 0.34,
        height: eyeH * 0.42,
      ),
      Paint()..color = const Color(0xFF0F172A),
    );

    // Glossy highlights
    canvas.drawCircle(
      center + Offset(isLeft ? -eyeW * 0.18 : -eyeW * 0.14, -eyeH * 0.18),
      eyeW * 0.17,
      Paint()..color = Colors.white,
    );
    canvas.drawCircle(
      center + Offset(eyeW * 0.18, eyeH * 0.18),
      eyeW * 0.08,
      Paint()..color = Colors.white.withOpacity(0.85),
    );

    // Upper eyelash
    final lashPaint = Paint()
      ..color = const Color(0xFF0F172A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.017
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(
      eyeRect.inflate(w * 0.004),
      math.pi * 1.08,
      math.pi * 0.84,
      false,
      lashPaint,
    );
  }

  void _drawMouth(Canvas canvas, Offset center, double w, double h) {
    final mouthPaint = Paint()
      ..color = const Color(0xFFB55D6E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.013
      ..strokeCap = StrokeCap.round;

    if (emotion == AnimeEmotion.speaking && talkAmount > 0.12) {
      final openH = h * (0.015 + talkAmount * 0.036);
      final openRect = Rect.fromCenter(
        center: center,
        width: w * (0.062 + talkAmount * 0.015),
        height: openH,
      );
      canvas.drawOval(openRect, Paint()..color = const Color(0xFFE06377));
      canvas.drawOval(
        Rect.fromCenter(
          center: center + Offset(0, openH * 0.18),
          width: openRect.width * 0.65,
          height: openH * 0.45,
        ),
        Paint()..color = const Color(0xFFFF9EB0),
      );
    } else if (emotion == AnimeEmotion.listening) {
      canvas.drawOval(
        Rect.fromCenter(center: center, width: w * 0.032, height: h * 0.022),
        Paint()..color = const Color(0xFFD96B7E),
      );
    } else if (emotion == AnimeEmotion.thinking) {
      canvas.drawLine(
        center + Offset(-w * 0.028, 0),
        center + Offset(w * 0.028, -h * 0.004),
        mouthPaint,
      );
    } else if (emotion == AnimeEmotion.happy) {
      canvas.drawArc(
        Rect.fromCenter(center: center - Offset(0, h * 0.01), width: w * 0.09, height: h * 0.045),
        0.15,
        math.pi - 0.3,
        false,
        mouthPaint,
      );
    } else {
      canvas.drawArc(
        Rect.fromCenter(center: center - Offset(0, h * 0.01), width: w * 0.075, height: h * 0.028),
        0.25,
        math.pi - 0.5,
        false,
        mouthPaint,
      );
    }
  }

  void _drawSparkle(Canvas canvas, Offset center, double r, Color color) {
    final p = Path()
      ..moveTo(center.dx, center.dy - r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx + r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy + r)
      ..quadraticBezierTo(center.dx, center.dy, center.dx - r, center.dy)
      ..quadraticBezierTo(center.dx, center.dy, center.dx, center.dy - r)
      ..close();
    canvas.drawPath(p, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _AnimePainter oldDelegate) => true;
}
