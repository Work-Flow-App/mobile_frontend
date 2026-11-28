import 'package:flutter/material.dart';

/// Visual language shared by the notification inbox, preferences and bell.
/// It deliberately follows the app's white/black Roboto theme, instead of
/// introducing a competing blue/purple notification theme.
abstract final class NotificationStyle {
  static const Color ink = Color(0xFF181D1A);
  static const Color muted = Color(0xFF67716D);
  static const Color canvas = Color(0xFFF8F9F8);
  static const Color border = Color(0xFFE6EBE7);
  static const Color accent = Color(0xFF18745B);
  static const Color accentLight = Color(0xFFEAF5F0);
  static const Color subtle = Color(0xFFF1F4F1);
  static const Color danger = Color(0xFFB83F43);

  static BorderRadius get cardRadius => BorderRadius.circular(20);

  static BoxDecoration card({bool highlighted = false}) => BoxDecoration(
        color: Colors.white,
        borderRadius: cardRadius,
        border: Border.all(
          color: highlighted ? const Color(0xFFBFDCCF) : border,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x09000000),
            blurRadius: 18,
            offset: Offset(0, 5),
          ),
        ],
      );

  static ButtonStyle get primaryButton => FilledButton.styleFrom(
        backgroundColor: ink,
        foregroundColor: Colors.white,
        minimumSize: const Size(48, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      );
}
