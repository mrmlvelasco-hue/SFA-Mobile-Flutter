import 'package:flutter/material.dart';

/// The palette of the "SFA Mobile & Portal — UI/UX Mockups" design (navy header, blue primary,
/// neutral cards, status tones). The names below the first block are the RN-era names still used
/// in a few places, mapped onto the new palette.
class AppColors {
  AppColors._();

  // --- mockup tokens ---------------------------------------------------------------------------
  static const Color navy = Color(0xFF0F2A5C); // headers, login background
  static const Color navyRaised = Color(0xFF17397A); // tiles on a navy header
  static const Color primary = Color(0xFF1F4E9E); // buttons, links, selected
  static const Color primaryDark = Color(0xFF163A77);
  static const Color background = Color(0xFFF4F6FA);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color border = Color(0xFFDCE2EC); // cards, dividers
  static const Color inputBorder = Color(0xFFC5CEDD);
  static const Color track = Color(0xFFE6EBF3); // progress-bar track
  static const Color tint = Color(0xFFEEF3FB); // badge / note background
  static const Color text = Color(0xFF0F1B2D);
  static const Color textSecondary = Color(0xFF55627A);
  static const Color textLabel = Color(0xFF3B4A63);
  static const Color textBody = Color(0xFF2B3A55);
  static const Color onNavyMuted = Color(0xFFC9D6EE);
  static const Color accent = Color(0xFFF6A54A); // route progress
  static const Color endCall = Color(0xFFB5450B);

  // status tones: background / foreground
  static const Color successBg = Color(0xFFE3F4E8);
  static const Color successFg = Color(0xFF14602E);
  static const Color success = Color(0xFF15803D);
  static const Color successOnNavy = Color(0xFF9FE3B4);
  static const Color warningBg = Color(0xFFFDEBD3);
  static const Color warningFg = Color(0xFF7A3E00);
  static const Color warningSoftBg = Color(0xFFFFF4E5);
  static const Color warningBorder = Color(0xFFF0C48A);
  static const Color infoBg = Color(0xFFDCE8FB);
  static const Color infoFg = Color(0xFF163A77);
  static const Color neutralBg = Color(0xFFEDF0F5);
  static const Color neutralFg = Color(0xFF3B4A63);
  static const Color danger = Color(0xFFB42318);
  static const Color dangerBg = Color(0xFFFDE8E7);

  // --- older names, mapped onto the palette ----------------------------------------------------
  static const Color white = surface;
  static const Color blue = primary;
  static const Color gray = track;
  static const Color gray2 = background;
  static const Color gray3 = textSecondary;
  static const Color grayFont = textBody;
  static const Color grayLight = textSecondary;
  static const Color green = successBg;
  static const Color orange = warningBg;
  static const Color red2 = danger;
  static const Color redLight = dangerBg;
}
