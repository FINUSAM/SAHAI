import 'package:flutter/material.dart';

import 'brand.dart';

/// Icon B (M8 frame 1): the S inside the tick circle, off-white on teal, in
/// a rounded square. The same shapes as the launcher icon
/// (`res/drawable/ic_launcher_foreground.xml`), drawn here so the app needs
/// no image file or SVG package.
class SahaiIcon extends StatelessWidget {
  const SahaiIcon({super.key, this.size = 48});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size / 4),
    child: CustomPaint(size: Size.square(size), painter: const _IconPainter()),
  );
}

class _IconPainter extends CustomPainter {
  const _IconPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Brand.teal);
    // The launcher icon's 108-unit canvas, of which the middle 72 show.
    canvas.scale(size.width / 72);
    canvas.translate(-18, -18);
    final stroke = Paint()
      ..color = Brand.paper
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(const Offset(54, 54), 26, stroke..strokeWidth = 4.5);
    canvas.translate(54, 54);
    canvas.scale(0.58);
    canvas.translate(-54, -54);
    final s = Path()
      ..moveTo(67, 41)
      ..cubicTo(65, 34, 58, 31, 53, 31)
      ..cubicTo(45, 31, 39.5, 35.5, 39.5, 42)
      ..cubicTo(39.5, 55.5, 68.5, 50, 68.5, 65)
      ..cubicTo(68.5, 73, 61.5, 77, 54, 77)
      ..cubicTo(46.5, 77, 41, 73.5, 39, 67);
    canvas.drawPath(s, stroke..strokeWidth = 10);
  }

  @override
  bool shouldRepaint(_IconPainter oldDelegate) => false;
}
