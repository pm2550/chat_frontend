import 'package:flutter/material.dart';

import '../constants/app_brand.dart';
import '../constants/app_colors.dart';

class PMChatLogo extends StatelessWidget {
  const PMChatLogo({
    super.key,
    this.size = 64,
    this.showWordmark = true,
    this.bright = false,
    this.centered = false,
  });

  final double size;
  final bool showWordmark;
  final bool bright;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    final textColor = bright ? Colors.white : AppColors.textPrimary;
    final subtitleColor =
        bright ? Colors.white.withValues(alpha: 0.78) : AppColors.textSecondary;

    final logo = size <= 0 ? const SizedBox.shrink() : PMChatMark(size: size);
    if (!showWordmark) return logo;

    final wordmark = Column(
      crossAxisAlignment:
          centered ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppBrand.name,
          style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: textColor,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
        ),
        const SizedBox(height: 2),
        Text(
          AppBrand.tagline,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: subtitleColor,
                fontWeight: FontWeight.w500,
                letterSpacing: 0,
              ),
        ),
      ],
    );

    return centered
        ? Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (size > 0) ...[
                logo,
                const SizedBox(height: 14),
              ],
              wordmark,
            ],
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (size > 0) ...[
                logo,
                const SizedBox(width: 12),
              ],
              wordmark,
            ],
          );
  }
}

class PMChatMark extends StatelessWidget {
  const PMChatMark({super.key, this.size = 56});

  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _PMChatMarkPainter(),
      ),
    );
  }
}

class PMChatPattern extends StatelessWidget {
  const PMChatPattern({
    super.key,
    required this.child,
    this.dense = false,
    this.dark = false,
  });

  final Widget child;
  final bool dense;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            gradient:
                dark ? AppColors.primaryGradient : AppColors.backgroundGradient,
          ),
        ),
        child,
      ],
    );
  }
}

class PMSectionHeader extends StatelessWidget {
  const PMSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: subtitle == null ? 22 : 36,
          decoration: BoxDecoration(
            gradient: AppColors.accentGradient,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w800,
                    ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 2),
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

class _PMChatMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    // Transparent mark: just the terracotta creature, no badge background.
    final pad = size.width * 0.04;
    final inner = size.width * 0.92;
    double px(double x) => pad + ((x - 96.0) / 800.0) * inner;
    double py(double y) => pad + ((y - 112.0) / 800.0) * inner;

    final body = Path()
      ..moveTo(px(455), py(524))
      ..cubicTo(px(418), py(482), px(368), py(452), px(326), py(455))
      ..cubicTo(px(266), py(458), px(214), py(500), px(184), py(562))
      ..cubicTo(px(174), py(598), px(162), py(646), px(146), py(686))
      ..cubicTo(px(138), py(708), px(152), py(738), px(192), py(753))
      ..cubicTo(px(272), py(782), px(382), py(796), px(482), py(793))
      ..cubicTo(px(594), py(790), px(696), py(758), px(748), py(706))
      ..cubicTo(px(788), py(666), px(806), py(604), px(800), py(546))
      ..cubicTo(px(794), py(484), px(752), py(430), px(682), py(414))
      ..cubicTo(px(604), py(398), px(522), py(436), px(455), py(524))
      ..close();

    final features = Path()
      // 3 head hairs
      ..moveTo(px(218), py(504))
      ..lineTo(px(527), py(194))
      ..moveTo(px(482), py(368))
      ..lineTo(px(551), py(297))
      ..moveTo(px(646), py(361))
      ..lineTo(px(669), py(338))
      // 2 hands
      ..moveTo(px(130), py(562))
      ..quadraticBezierTo(px(156), py(554), px(184), py(552))
      ..moveTo(px(800), py(554))
      ..quadraticBezierTo(px(830), py(546), px(859), py(543))
      // 2 legs
      ..moveTo(px(324), py(786))
      ..lineTo(px(324), py(828))
      ..moveTo(px(571), py(786))
      ..lineTo(px(571), py(828));

    final strokePaint = Paint()
      ..color = const Color(0xFFCC6E5D)
      ..style = PaintingStyle.stroke
      ..strokeWidth = inner * (46.0 / 800.0)
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.drawPath(body, strokePaint);
    canvas.drawPath(features, strokePaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
