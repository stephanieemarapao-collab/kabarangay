import 'package:flutter/material.dart';

/// KaBarangay design tokens: navy + teal civic identity
/// (layout ideas from the VaultWise reference, adapted for a barangay).
abstract final class KbColors {
  // Brand
  static const navy950 = Color(0xFF071529);
  static const navy900 = Color(0xFF0B1F3A);
  static const navy800 = Color(0xFF102A43);
  static const navy700 = Color(0xFF1B3A5C);
  static const teal700 = Color(0xFF0B8A7E);
  static const teal600 = Color(0xFF0FA99A);
  static const teal500 = Color(0xFF16B8AE);
  static const teal50 = Color(0xFFE7F7F5);

  // Surfaces
  static const background = Color(0xFFF3F6FA);
  static const card = Color(0xFFFFFFFF);
  static const surfaceAlt = Color(0xFFF8FAFC);
  static const border = Color(0xFFE5EAF0);
  static const borderStrong = Color(0xFFD5DDE7);

  // Text
  static const text = Color(0xFF10243E);
  static const textMuted = Color(0xFF64748B);
  static const textFaint = Color(0xFF94A3B8);

  // Status
  static const success = Color(0xFF16A34A);
  static const warning = Color(0xFFD97706); // amber, readable on white
  static const error = Color(0xFFDC2626);
  static const info = Color(0xFF2563EB);

  static const heroGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [navy900, Color(0xFF0D3350), Color(0xFF0B4A55)],
  );

  static const tealGradient = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [teal500, teal700],
  );
}

abstract final class KbSpace {
  static const xs = 4.0, sm = 8.0, md = 16.0, lg = 24.0, xl = 32.0, xxl = 48.0;
  static const radius = 16.0;
  static const radiusSm = 12.0;
  static const radiusXs = 8.0;
  static const radiusLg = 22.0;
}

abstract final class KbShadows {
  static const card = [
    BoxShadow(color: Color(0x0D0B1F3A), blurRadius: 3, offset: Offset(0, 1)),
    BoxShadow(color: Color(0x0F0B1F3A), blurRadius: 16, offset: Offset(0, 6)),
  ];
  static const raised = [
    BoxShadow(color: Color(0x1A0B1F3A), blurRadius: 28, offset: Offset(0, 12)),
  ];
}

abstract final class KbMotion {
  static const fast = Duration(milliseconds: 150);
  static const normal = Duration(milliseconds: 250);
  static const curve = Curves.easeOutCubic;
}
