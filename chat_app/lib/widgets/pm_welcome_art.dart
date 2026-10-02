import 'package:flutter/material.dart';
import '../design/tokens.dart';
import 'pm_brand.dart';

/// A single compressed, static illustration; no idle animation or GPU loop.
class PMWelcomeArt extends StatelessWidget {
  const PMWelcomeArt({super.key, this.size = 240});
  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(PMRadius.xl),
        child: Image.asset(
          'assets/images/pm-sky-garden-v1.webp',
          width: size * 2.2,
          height: size,
          cacheWidth: 1024,
          fit: BoxFit.cover,
          filterQuality: FilterQuality.medium,
          semanticLabel: '云海之上的花园与天文台',
          errorBuilder: (_, __, ___) => SizedBox(
              width: size,
              height: size,
              child: const Center(child: PMChatMark(size: 72))),
        ),
      );
}
