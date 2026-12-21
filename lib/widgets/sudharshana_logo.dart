import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/language_provider.dart';

class SudharshanaLogo extends StatefulWidget {
  final double size;
  final Color color;

  const SudharshanaLogo({
    super.key,
    this.size = 48,
    this.color = const Color(0xFFF59E0B),
  });

  @override
  State<SudharshanaLogo> createState() => _SudharshanaLogoState();
}

class _SudharshanaLogoState extends State<SudharshanaLogo>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 14),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: CustomPaint(
        size: Size.square(widget.size),
        painter: _ChakraPainter(widget.color),
      ),
    );
  }
}

class _ChakraPainter extends CustomPainter {
  final Color color;
  _ChakraPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.41;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.05;

    canvas.drawCircle(center, radius, stroke);
    canvas.drawCircle(center, radius * 0.44, stroke);
    canvas.drawCircle(center, radius * 0.14, Paint()..color = color);

    final rayPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.036;

    for (var i = 0; i < 12; i++) {
      final angle = (2 * math.pi / 12) * i;
      final outer = Offset(
        center.dx + math.cos(angle) * radius * 1.14,
        center.dy + math.sin(angle) * radius * 1.14,
      );
      canvas.drawLine(center, outer, rayPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class LanguageToggleButton extends StatelessWidget {
  final bool darkSurface;
  const LanguageToggleButton({super.key, this.darkSurface = true});

  @override
  Widget build(BuildContext context) {
    final lang = context.watch<LanguageProvider>();
    return InkWell(
      onTap: lang.toggle,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: darkSurface ? const Color(0x1FFFFFFF) : const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: darkSurface ? const Color(0x80F59E0B) : const Color(0xFFFCD34D),
          ),
        ),
        child: Text(
          lang.isKn ? 'EN' : 'ಕನ್ನಡ',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: darkSurface ? const Color(0xFFFDE68A) : const Color(0xFF92400E),
          ),
        ),
      ),
    );
  }
}
