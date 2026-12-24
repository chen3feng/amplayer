import 'package:flutter/material.dart';

/// Remastered Bento skin tokens (Winamp 5.9.2 default skin reference): dark
/// graphite panels, rounded silver buttons, white display text, Bento blue
/// accents and the orange lightning bolt, rendered as crisp vectors.
class Skin {
  Skin._();

  // Frame / bevel
  static const Color windowEdge = Color(0xFF08090A);
  static const Color panelHi = Color(0xFFF4F5F6);
  static const Color panelLo = Color(0xFF6E7176);
  static const Color bevelDark = Color(0xFF2A2C2F);

  // Text
  static const Color textDark = Color(0xFF17191C);
  static const Color textLight = Color(0xFFECEEF1);
  static const Color textDim = Color(0xFF9CA2AA);

  // Display
  static const Color screenTop = Color(0xFF181B1F);
  static const Color screenMid = Color(0xFF0C0E11);
  static const Color screenBottom = Color(0xFF050607);

  // Accents. The names are kept from the previous skin so every panel picks
  // up the Bento palette: "green" is the Bento blue LED/accent, "gold" is the
  // silver label colour.
  static const Color green = Color(0xFF4FA3E8);
  static const Color greenGlow = Color(0xFF9FD4FF);
  static const Color greenDim = Color(0xFF1D3A52);
  static const Color teal = Color(0xFFC3CBD4);
  static const Color gold = Color(0xFFC6CBD1);
  static const Color goldBright = Color(0xFFF4F6F8);
  static const Color goldDark = Color(0xFF565A60);
  static const Color yellow = Color(0xFFE6E9EC);
  static const Color red = Color(0xFFF0644A);
  static const Color orange = Color(0xFFFF9A1F);
  static const Color orangeDeep = Color(0xFFE8730A);

  /// Primary Bento blue accent.
  static const Color accent = Color(0xFF4FA3E8);
  static const Color accentBright = Color(0xFF9FD4FF);

  // Playlist selection (Bento blue)
  static const Color blueHi = Color(0xFF6FB3EE);
  static const Color blue = Color(0xFF2E6EA8);
  static const Color blueLo = Color(0xFF163D63);

  static const LinearGradient windowGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFF383B40),
      Color(0xFF282A2E),
      Color(0xFF1C1E21),
      Color(0xFF232529),
    ],
    stops: [0.0, 0.28, 0.8, 1.0],
  );

  static const LinearGradient titleGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF3D4045), Color(0xFF26282C), Color(0xFF1B1D20)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient screenGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [screenTop, screenMid, screenBottom],
    stops: [0.0, 0.55, 1.0],
  );
}

/// Raised silver Bento button surface (rounded, glossy bevel).
BoxDecoration raisedDecoration({bool pressed = false}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(4),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: pressed
          ? const [
              Color(0xFF7F8B99),
              Color(0xFFA9B4C0),
              Color(0xFF8E99A6),
            ]
          : const [
              Color(0xFFFFFFFF),
              Color(0xFFE6E8EB),
              Color(0xFFC4C7CC),
              Color(0xFFA6AAB0),
            ],
      stops: pressed ? const [0.0, 0.5, 1.0] : const [0.0, 0.18, 0.72, 1.0],
    ),
    border: Border.all(
      color: pressed ? const Color(0xFF4C5866) : const Color(0xFF787C82),
      width: 1,
    ),
    boxShadow: pressed
        ? null
        : const [
            BoxShadow(
              color: Color(0x55000000),
              blurRadius: 2,
              offset: Offset(0, 1),
            ),
          ],
  );
}

/// Sunken groove / inset field surface.
BoxDecoration insetDecoration({Color? color, Gradient? gradient}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(3),
    color: gradient == null ? (color ?? const Color(0xFF101215)) : null,
    gradient: gradient,
    border: Border.all(color: const Color(0xFF2A2D31), width: 1),
  );
}

/// Black screen surface with a crisp inner border.
BoxDecoration screenDecoration({double radius = 6}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: Skin.screenGradient,
    border: Border.all(color: const Color(0xFF2B2E33), width: 1.5),
    boxShadow: const [
      BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 1)),
    ],
  );
}

/// Common text styles for the remastered Bento skin.
class SkinText {
  SkinText._();

  static const TextStyle base = TextStyle(
    fontFamily: 'BarlowSemiCondensed',
    color: Skin.textDark,
    height: 1.0,
  );

  static TextStyle button([double size = 14]) => base.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.3,
    color: Skin.textDark,
  );

  static TextStyle title([double size = 15]) => base.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: 2.2,
    color: Skin.textLight,
    shadows: const [
      Shadow(color: Color(0xCC000000), offset: Offset(0, 1), blurRadius: 1),
    ],
  );

  static TextStyle label([double size = 13]) => base.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.2,
    color: Skin.textLight,
  );

  static TextStyle white([double size = 18]) => base.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.3,
    color: const Color(0xFFF7F8F9),
  );
}
