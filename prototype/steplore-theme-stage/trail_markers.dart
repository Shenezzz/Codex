import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../trail_theme.dart';

enum TrailMarker { explorer, park, food, shop, landmark }

Future<Uint8List> drawTrailMarker(TrailMarker marker) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final fill = Paint();
  final ink = Paint()..color = trailInk;
  final stroke = Paint()
    ..color = trailInk
    ..style = PaintingStyle.stroke
    ..strokeWidth = 2.5
    ..strokeJoin = StrokeJoin.round
    ..strokeCap = StrokeCap.round;

  if (marker == TrailMarker.explorer) {
    canvas.drawCircle(const Offset(24, 26), 19, fill..color = trailIvory);
    canvas.drawCircle(const Offset(24, 24), 18, fill..color = trailLeaf);
    canvas.drawCircle(const Offset(24, 24), 18, stroke);
    final arrow = Path()
      ..moveTo(24, 12)..lineTo(33, 33)..lineTo(24, 28)..lineTo(15, 33)..close();
    canvas.drawPath(arrow, fill..color = trailPeach);
    canvas.drawPath(arrow, stroke);
  } else {
    final pin = Path()
      ..moveTo(24, 44)
      ..cubicTo(22, 42, 8, 29, 8, 20)
      ..cubicTo(8, 0, 40, 0, 40, 20)
      ..cubicTo(40, 29, 26, 42, 24, 44)..close();
    canvas.drawPath(pin, fill..color = switch (marker) {
      TrailMarker.park => trailLeaf,
      TrailMarker.food => trailPeach,
      TrailMarker.shop => const Color(0xfff8d47f),
      _ => const Color(0xffd3e4c9),
    });
    canvas.drawPath(pin, stroke);
    switch (marker) {
      case TrailMarker.park:
        canvas.drawPath(Path()..moveTo(24, 11)..lineTo(31, 23)
          ..lineTo(26, 23)..lineTo(26, 27)..lineTo(22, 27)
          ..lineTo(22, 23)..lineTo(17, 23)..close(), ink);
      case TrailMarker.food:
        canvas.drawRRect(RRect.fromRectAndRadius(
          const Rect.fromLTWH(17, 15, 12, 11), const Radius.circular(3),
        ), ink);
        canvas.drawCircle(const Offset(29, 20), 3, stroke);
      case TrailMarker.shop:
        canvas.drawRRect(RRect.fromRectAndRadius(
          const Rect.fromLTWH(17, 16, 14, 12), const Radius.circular(2),
        ), ink);
        canvas.drawArc(const Rect.fromLTWH(21, 11, 6, 10), 3.14, 3.14, false, stroke);
      case TrailMarker.landmark:
        canvas.drawPath(Path()..moveTo(24, 11)..lineTo(31, 18)..lineTo(17, 18)..close(), ink);
        canvas.drawRect(const Rect.fromLTWH(18, 25, 12, 2), ink);
        for (final x in [20.0, 24.0, 28.0]) {
          canvas.drawRect(Rect.fromLTWH(x - 1, 18, 2, 8), ink);
        }
      case TrailMarker.explorer:
        break;
    }
  }
  final picture = recorder.endRecording();
  final image = await picture.toImage(48, 48);
  try {
    return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}
