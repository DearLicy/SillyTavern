import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'kit.dart';

/// Cover art is drawn locally. The library itself is always empty on first use.
class CardFan extends StatelessWidget {
  const CardFan({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: RepaintBoundary(
      child: SizedBox(
        width: 300,
        height: 214,
        child: CustomPaint(painter: _Cover(context.night)),
      ),
    ),
  );
}

class _Cover extends CustomPainter {
  const _Cover(this.dark);
  final bool dark;
  static const gold = Color(0xffecca8c);
  static const paper = Color(0xfffff5d9);
  @override
  void paint(Canvas c, Size size) {
    final scale = math.min(size.width / 300, size.height / 214);
    c.translate(size.width / 2, size.height / 2);
    c.scale(scale);
    final pen = Paint();
    void star(double x, double y, double r, Color color) {
      final shape = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + .14 * r, y - .1 * r, x + r * .76, y)
        ..quadraticBezierTo(x + .14 * r, y + .1 * r, x, y + r)
        ..quadraticBezierTo(x - .14 * r, y + .1 * r, x - r * .76, y)
        ..quadraticBezierTo(x - .14 * r, y - .1 * r, x, y - r);
      c.drawPath(shape, pen..color = color);
    }

    void card(int side) {
      c.save();
      c.translate(side * 50, side == 0 ? -9 : 6);
      c.rotate(side * .3);
      final front = side == 0;
      const frame = Rect.fromLTRB(-55, -80, 55, 80);
      final edge = RRect.fromRectAndRadius(frame, const Radius.circular(12));
      c.drawShadow(
        Path()..addRRect(edge),
        Colors.black.withValues(alpha: .48),
        9,
        false,
      );
      c.drawRRect(
        edge,
        pen..color = front ? const Color(0xff252328) : const Color(0xfffaf5e8),
      );
      c.save();
      c.clipRRect(edge.deflate(4));
      const colors = [Color(0xffddd4bf), Color(0xff424042), Color(0xffb6bfbb)];
      c.drawRect(frame, pen..color = colors[side + 1]);
      final random = math.Random(side + 3);
      if (front) {
        for (var i = 0; i < 49; i++) {
          c.drawCircle(
            Offset(
              random.nextDouble() * 98 - 49,
              random.nextDouble() * 87 - 74,
            ),
            random.nextDouble() * .65 + .15,
            pen..color = paper,
          );
        }
        c.drawCircle(const Offset(0, -20), 24, pen..color = gold);
        c.drawCircle(const Offset(9, -27), 20, pen..color = colors[1]);
        star(-28, -46, 7, paper);
        star(13, -20, 6, paper);
        star(32, -10, 3, gold);
      } else {
        c.drawCircle(Offset(side * 21, -23), 18, pen..color = paper);
        for (int i = 0; i < 20; i++) {
          final y = i * 4 - 68.0;
          c.drawLine(
            Offset(-50, y),
            Offset(50, y),
            Paint()
              ..color = paper.withValues(alpha: .45)
              ..strokeWidth = .5,
          );
        }
      }
      for (var i = 0; i < 3; i++) {
        final layer = Path()..moveTo(-57, 90);
        for (int n = -57; n < 58; n++) {
          final y =
              18 +
              i * 16 +
              math.sin(n / 18 + i * 3 + side) * 12 +
              math.cos(n / 9 + i) * 5 +
              random.nextDouble() * 3;
          layer.lineTo(n.toDouble(), y);
        }
        layer.lineTo(58, 90);
        c.drawPath(
          layer,
          pen
            ..color = (front
                ? const [
                    Color(0xffafa592),
                    Color(0xff736e66),
                    Color(0xff29272a),
                  ]
                : const [
                    Color(0xff97978a),
                    Color(0xff605e59),
                    Color(0xff333434),
                  ])[i],
        );
      }
      for (int i = 0; i < 42; i++) {
        final x = random.nextDouble() * 100 - 50;
        final h = 10 + random.nextDouble() * 26 + x.abs() * .55;
        final tree = Path()..moveTo(x, 61 - h);
        for (int k = 0; k < 6; k++) {
          tree.lineTo(x + (k + 2) * h * .019, 61 - h + (k + 2) * h / 7);
          tree.lineTo(x + (k + 1) * h * .012, 61 - h + (k + 1.7) * h / 7);
        }
        for (int k = 5; k >= 0; k--) {
          tree.lineTo(x - (k + 2) * h * .019, 61 - h + (k + 2) * h / 7);
          tree.lineTo(x - (k + 1) * h * .012, 61 - h + (k + 1.7) * h / 7);
        }
        c.drawPath(tree, pen..color = const Color(0xff29272a));
      }
      c.drawRect(
        const Rect.fromLTRB(-56, 60, 56, 80),
        pen..color = const Color(0xff29272a),
      );
      c.restore();
      c.drawRRect(
        edge.deflate(6),
        Paint()
          ..color = gold
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7,
      );
      if (front) {
        star(0, 60, 7, gold);
        for (final d in [-1, 1]) {
          c.drawLine(
            Offset(d * 12, 60),
            Offset(d * 30, 60),
            Paint()
              ..color = gold
              ..strokeWidth = .6,
          );
        }
      }
      c.restore();
    }

    card(-1);
    card(1);
    card(0);
    final accent = dark ? gold : const Color(0xffb6854b);
    star(-118, -55, 11, accent);
    star(87, -87, 9, accent);
    star(130, 20, 7, accent);
    star(-125, 42, 5, accent);
  }

  @override
  bool shouldRepaint(_Cover oldDelegate) => dark != oldDelegate.dark;
}
