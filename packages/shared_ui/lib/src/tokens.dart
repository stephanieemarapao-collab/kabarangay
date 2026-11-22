import 'package:flutter/material.dart';

/// KaBarangay design tokens (inspired by the VaultWise reference layout).
abstract final class KbColors {
  static const navy900 = Color(0xFF0B1F3A);
  static const navy800 = Color(0xFF102A43);
  static const teal600 = Color(0xFF0FA99A);
  static const teal500 = Color(0xFF16B8AE);
  static const background = Color(0xFFF3F6FA);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE5EAF0);
  static const text = Color(0xFF10243E);
  static const textMuted = Color(0xFF64748B);
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFF59E0B);
  static const error = Color(0xFFDC2626);
  static const info = Color(0xFF2563EB);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy900, Color(0xFF0E3B4F), navy800],
  );
}

abstract final class KbSpace {
  static const xs = 4.0, sm = 8.0, md = 16.0, lg = 24.0, xl = 32.0;
  static const radius = 16.0;
  static const radiusSm = 12.0;
}
