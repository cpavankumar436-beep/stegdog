import 'package:flutter/material.dart';

class AppTheme {
  // Colors
  static const bg       = Color(0xFF0F1117);
  static const surface  = Color(0xFF171B26);
  static const card     = Color(0xFF1E2233);
  static const border   = Color(0xFF2A2F45);
  static const violet   = Color(0xFF7C5CFC);
  static const violetLt = Color(0xFF9B82FF);
  static const pink     = Color(0xFFFF5CA8);
  static const teal     = Color(0xFF00D4AA);
  static const textPri  = Color(0xFFF0F2FF);
  static const textSec  = Color(0xFF8890B0);
  static const textMut  = Color(0xFF3D4460);
  static const success  = Color(0xFF00C87A);
  static const error    = Color(0xFFFF4D6A);

  static const gradient = LinearGradient(
    colors: [violet, pink],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const gradientTeal = LinearGradient(
    colors: [teal, violet],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static ThemeData get theme => ThemeData(
    scaffoldBackgroundColor: bg,
    colorScheme: const ColorScheme.dark(primary: violet, surface: surface),
    fontFamily: 'sans-serif',
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: card,
      hintStyle: const TextStyle(color: textMut, fontSize: 14),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: violet, width: 1.5),
      ),
    ),
  );
}
