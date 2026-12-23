import 'package:flutter/material.dart';

/// Remastered Winamp3 skin tokens: same silver-and-gold identity, crisp
/// vector rendering, high-contrast accents.
class Skin {
  Skin._();

  // Frame / bevel
  static const Color windowEdge = Color(0xFF2B2E33);
  static const Color panelHi = Color(0xFFFAFBFC);
  static const Color panelLo = Color(0xFF646870);
  static const Color bevelDark = Color(0xFF3A3D43);

  // Text
  static const Color textDark = Color(0xFF14161A);
  static const Color textLight = Color(0xFFF4F6F8);
  static const Color textDim = Color(0xFFB9BEC6);

  // Display
  static const Color screenTop = Color(0xFF101516);
  static const Color screenMid = Color(0xFF060909);
  static const Color screenBottom = Color(0xFF020303);

  // Accents
  static const Color green = Color(0xFF74FF4A);
  static const Color greenGlow = Color(0xFF9DFF7A);
  static const Color greenDim = Color(0xFF1B4A15);
  static const Color teal = Color(0xFF8AEBD0);
  static const Color gold = Color(0xFFE2BC45);
  static const Color goldBright = Color(0xFFFFE07A);
  static const Color goldDark = Color(0xFF6A5214);
  static const Color yellow = Color(0xFFEDE84A);
  static const Color red = Color(0xFFF55A3C);
  static const Color orange = Color(0xFFFFA51F);
  static const Color orangeDeep = Color(0xFFE8730A);

  // Playlist selection
  static const Color blueHi = Color(0xFF5C7BFF);
  static const Color blue = Color(0xFF1F3FDE);
  static const Color blueLo = Color(0xFF0B1E86);

  static const LinearGradient windowGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFE6E9ED),
      Color(0xFFCDD1D7),
      Color(0xFFB9BDC4),
      Color(0xFFC4C8CE),
    ],
    stops: [0.0, 0.3, 0.78, 1.0],
  );

  static const LinearGradient titleGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [Color(0xFF15171A), Color(0xFF353A41), Color(0xFF1F2226)],
    stops: [0.0, 0.5, 1.0],
  );

  static const LinearGradient screenGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [screenTop, screenMid, screenBottom],
    stops: [0.0, 0.55, 1.0],
  );
}

/// Raised metallic button surface (crisp square Winamp-style bevel).
BoxDecoration raisedDecoration({bool pressed = false}) {
  final Color tl = pressed ? const Color(0xFF5F636B) : Skin.panelHi;
  final Color br = pressed ? const Color(0xFFF3F4F5) : Skin.panelLo;
  return BoxDecoration(
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: pressed
          ? const [Color(0xFFA4A9B1), Color(0xFFC8CCD2)]
          : const [Color(0xFFF1F3F5), Color(0xFFD2D6DB), Color(0xFFB3B8BF)],
      stops: pressed ? null : const [0.0, 0.45, 1.0],
    ),
    border: Border(
      top: BorderSide(color: tl, width: 1.5),
      left: BorderSide(color: tl, width: 1.5),
      right: BorderSide(color: br, width: 1.5),
      bottom: BorderSide(color: br, width: 1.5),
    ),
  );
}

/// Sunken groove / inset field surface.
BoxDecoration insetDecoration({
  Color? color,
  Gradient? gradient,
}) {
  return BoxDecoration(
    color: gradient == null ? (color ?? const Color(0xFF3A3D43)) : null,
    gradient: gradient,
    border: Border(
      top: BorderSide(color: const Color(0xFF2E3136), width: 1.5),
      left: BorderSide(color: const Color(0xFF2E3136), width: 1.5),
      right: BorderSide(color: const Color(0xFFEFF1F3), width: 1.5),
      bottom: BorderSide(color: const Color(0xFFEFF1F3), width: 1.5),
    ),
  );
}

/// Black screen surface with a crisp inner border.
BoxDecoration screenDecoration({double radius = 4}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: Skin.screenGradient,
    border: Border.all(color: const Color(0xFF1C1F22), width: 1.5),
    boxShadow: const [
      BoxShadow(
        color: Color(0x66000000),
        blurRadius: 3,
        offset: Offset(0, 1),
      ),
    ],
  );
}

/// Common text styles for the remastered skin.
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
        letterSpacing: 2.6,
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
