import 'package:flutter/material.dart';

import '../trail_theme.dart';

/// An original map illustration for the StepLore welcome screen.
class TrailIllustration extends StatelessWidget {
  const TrailIllustration({super.key});

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
    child: SizedBox(
      height: 145,
      width: 360,
      child: CustomPaint(painter: _TrailPainter()),
    ),
  );
}

class _TrailPainter extends CustomPainter {
  const _TrailPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 145);
    final frame = RRect.fromRectAndRadius(
      const Rect.fromLTWH(1, 1, 358, 143),
      const Radius.circular(25),
    );
    canvas.save();
    canvas.clipRRect(frame);
    canvas.drawColor(const Color(0xffdcebc0), BlendMode.src);
    final paint = Paint();

    void shape(Path path, int color, {bool outline = false}) {
      canvas.drawPath(
        path,
        paint
          ..color = Color(color)
          ..style = PaintingStyle.fill,
      );
      if (outline) {
        canvas.drawPath(
          path,
          Paint()
            ..color = trailInk
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5
            ..strokeJoin = StrokeJoin.round
            ..strokeCap = StrokeCap.round,
        );
      }
    }

    canvas.drawCircle(
      const Offset(274, 43),
      24,
      paint..color = const Color(0xffffd474),
    );
    shape(
      Path()
        ..moveTo(0, 107)
        ..quadraticBezierTo(46, 93, 94, 40)
        ..quadraticBezierTo(112, 18, 128, 37)
        ..lineTo(181, 97)
        ..quadraticBezierTo(207, 72, 239, 64)
        ..quadraticBezierTo(280, 45, 360, 104)
        ..lineTo(360, 145)
        ..lineTo(0, 145)
        ..close(),
      0xff9cc196,
    );
    shape(
      Path()
        ..moveTo(78, 57)
        ..lineTo(100, 33)
        ..quadraticBezierTo(113, 22, 126, 34)
        ..lineTo(146, 57)
        ..lineTo(127, 53)
        ..lineTo(117, 60)
        ..lineTo(107, 49)
        ..lineTo(94, 57)
        ..close(),
      0xffedf3d7,
    );
    shape(
      Path()
        ..moveTo(0, 110)
        ..quadraticBezierTo(63, 66, 143, 93)
        ..quadraticBezierTo(188, 112, 222, 99)
        ..quadraticBezierTo(281, 68, 360, 108)
        ..lineTo(360, 145)
        ..lineTo(0, 145)
        ..close(),
      0xff6d9c69,
    );
    shape(
      Path()
        ..moveTo(100, 145)
        ..cubicTo(73, 126, 143, 107, 179, 104)
        ..cubicTo(220, 101, 226, 86, 237, 74)
        ..lineTo(245, 75)
        ..cubicTo(230, 100, 219, 109, 188, 116)
        ..cubicTo(154, 124, 145, 133, 150, 145)
        ..close(),
      0xfff8dca0,
    );

    void tree(double x, double y, double scale) {
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(scale);
      shape(
        Path()
          ..moveTo(-2, 14)
          ..lineTo(-2, 3)
          ..lineTo(2, 3)
          ..lineTo(2, 14)
          ..close(),
        0xff785b43,
      );
      shape(
        Path()
          ..moveTo(0, -26)
          ..lineTo(12, -6)
          ..lineTo(8, -6)
          ..lineTo(15, 6)
          ..lineTo(-15, 6)
          ..lineTo(-8, -6)
          ..lineTo(-12, -6)
          ..close(),
        0xff37674e,
        outline: true,
      );
      canvas.restore();
    }

    tree(28, 112, 1.05);
    tree(56, 106, .72);
    tree(320, 112, .85);
    tree(340, 120, 1.05);

    shape(
      Path()
        ..moveTo(242, 75)
        ..cubicTo(216, 54, 223, 32, 241, 32)
        ..cubicTo(260, 32, 267, 54, 242, 75)
        ..close(),
      0xffff966e,
      outline: true,
    );
    canvas.drawCircle(
      const Offset(242, 48),
      6,
      paint..color = const Color(0xfffff6df),
    );
    canvas.restore();
    canvas.drawRRect(
      frame,
      Paint()
        ..color = trailInk
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(_TrailPainter oldDelegate) => false;
}
