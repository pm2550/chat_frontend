import 'package:flutter/material.dart';

class AppColors {
  // PM chat brand palette
  static const Color primary = Color(0xFF356957);
  static const Color primaryDark = Color(0xFF254B3D);
  static const Color primaryLight = Color(0xFF8CAE88);

  static const Color secondary = Color(0xFF5E8B75);
  static const Color secondaryDark = Color(0xFF3D6A53);
  static const Color accent = Color(0xFFC89474);
  static const Color accentGold = Color(0xFFD6B674);

  static const Color ink = Color(0xFF223C35);
  static const Color cloud = Color(0xFFF5F6F0);
  static const Color mist = Color(0xFFEBEFE5);
  static const Color pixelBlue = Color(0xFFE5EEE4);
  static const Color pixelMint = Color(0xFFEAF0E3);
  static const Color pixelCoral = Color(0xFFF7EDE2);

  static const Color surface = Color(0xFFFFFFFF);
  static const Color background = cloud;
  static const Color card = Color(0xFFFFFFFF);

  static const Color textPrimary = ink;
  static const Color textSecondary = Color(0xFF62736B);
  static const Color textTertiary = Color(0xFF79867B);
  static const Color textWhite = Color(0xFFFFFFFF);

  static const Color border = Color(0xFFD5DFD2);
  static const Color borderLight = Color(0xFFE3E9DD);

  static const Color success = Color(0xFF10B981);
  static const Color warning = Color(0xFFF59E0B);
  static const Color error = Color(0xFFEF4444);
  static const Color info = Color(0xFF3B82F6);

  // 在线状态颜色
  static const Color online = Color(0xFF10B981);
  static const Color away = Color(0xFFF59E0B);
  static const Color busy = Color(0xFFEF4444);
  static const Color offline = Color(0xFF6B7280);

  static const Color messageReceived = Color(0xFFFFFFFF);
  static const Color messageSent = primary;
  static const Color messageTime = Color(0xFF708174);

  static const LinearGradient primaryGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primaryDark, primary, primaryLight],
  );

  static const LinearGradient backgroundGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [cloud, Color(0xFFEEF3E7), cloud],
  );

  static const LinearGradient messageGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [primary, Color(0xFF527E65)],
  );

  static const LinearGradient accentGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [accent, accentGold],
  );

  static const BoxShadow cardShadow = BoxShadow(
    color: Color(0x14223C35),
    blurRadius: 24,
    offset: Offset(0, 8),
  );

  static const BoxShadow appBarShadow = BoxShadow(
    color: Color(0x08223C35),
    blurRadius: 10,
    offset: Offset(0, 4),
  );
}
