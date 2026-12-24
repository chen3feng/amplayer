import 'package:flutter/material.dart';

/// Selectable colour schemes. [original] reproduces the NeoAmp / Winamp3-style
/// indigo panels, steel buttons, green LCD and gold faders; [bento] is the
/// dark graphite Winamp 5.9 Bento palette.
enum AppTheme { original, bento }

/// Immutable colour palette for one theme.
class SkinPalette {
  final String label;
  final Color windowEdge, panelHi, panelLo, bevelDark;
  final Color textDark, textLight, textDim, onButton;
  final Color screenTop, screenMid, screenBottom;
  final Color green, greenGlow, greenDim, teal;
  final Color gold, goldBright, goldDark, yellow, red, orange, orangeDeep;
  final Color accent, accentBright;
  final Color blueHi, blue, blueLo;
  final Color titleBarBorder, titleInnerBorder, titleRule, titleRuleBright;
  final Color ledBorderOn, ledBorderOff;
  final Color menuBg, menuBorder;
  final Color insetFill, insetBorder, screenBorder;
  final List<Color> buttonGradient, buttonPressedGradient;
  final Color buttonBorder, buttonPressedBorder;
  final List<Color> windowGradient, titleGradient, screenGradient;
  final List<Color> seekGroove, sliderGroove, knobGradient;
  final Color sliderGrooveBorder, sliderHighlight;
  final Color knobBorder, knobGrip, knobGripHighlight;
  final Color volumeGroove, volumeGrooveBorder;
  final List<Color> mutedFill, seekFill, seekFillDisabled;
  final List<Color> spectrumColors;
  final Color spectrumPeak, spectrumBaseline, spectrumReflection;
  final Color eqGrid, eqGridBright, eqCurveDisabled, eqCurveDot;
  final List<Color> eqGraphBg;
  final List<Color> playlistBg;
  final List<Color> playlistCurrent, playlistCurrentBorder;
  final List<Color> playlistSelected, playlistSelectedBorder;
  final Color scrollThumb, scrollTrack, scrollBorder;
  final Color selectionOverlay, hintColor;
  final List<Color> appBg;
  final Color displayColor, displayDim;

  const SkinPalette({
    required this.label,
    required this.windowEdge,
    required this.panelHi,
    required this.panelLo,
    required this.bevelDark,
    required this.textDark,
    required this.textLight,
    required this.textDim,
    required this.onButton,
    required this.screenTop,
    required this.screenMid,
    required this.screenBottom,
    required this.green,
    required this.greenGlow,
    required this.greenDim,
    required this.teal,
    required this.gold,
    required this.goldBright,
    required this.goldDark,
    required this.yellow,
    required this.red,
    required this.orange,
    required this.orangeDeep,
    required this.accent,
    required this.accentBright,
    required this.blueHi,
    required this.blue,
    required this.blueLo,
    required this.titleBarBorder,
    required this.titleInnerBorder,
    required this.titleRule,
    required this.titleRuleBright,
    required this.ledBorderOn,
    required this.ledBorderOff,
    required this.menuBg,
    required this.menuBorder,
    required this.insetFill,
    required this.insetBorder,
    required this.screenBorder,
    required this.buttonGradient,
    required this.buttonPressedGradient,
    required this.buttonBorder,
    required this.buttonPressedBorder,
    required this.windowGradient,
    required this.titleGradient,
    required this.screenGradient,
    required this.seekGroove,
    required this.sliderGroove,
    required this.knobGradient,
    required this.sliderGrooveBorder,
    required this.sliderHighlight,
    required this.knobBorder,
    required this.knobGrip,
    required this.knobGripHighlight,
    required this.volumeGroove,
    required this.volumeGrooveBorder,
    required this.mutedFill,
    required this.seekFill,
    required this.seekFillDisabled,
    required this.spectrumColors,
    required this.spectrumPeak,
    required this.spectrumBaseline,
    required this.spectrumReflection,
    required this.eqGrid,
    required this.eqGridBright,
    required this.eqCurveDisabled,
    required this.eqCurveDot,
    required this.eqGraphBg,
    required this.playlistBg,
    required this.playlistCurrent,
    required this.playlistCurrentBorder,
    required this.playlistSelected,
    required this.playlistSelectedBorder,
    required this.scrollThumb,
    required this.scrollTrack,
    required this.scrollBorder,
    required this.selectionOverlay,
    required this.hintColor,
    required this.appBg,
    required this.displayColor,
    required this.displayDim,
  });

  /// Default: NeoAmp / Winamp3-style indigo, green LCD, gold faders.
  static const SkinPalette original = SkinPalette(
    label: 'Original',
    windowEdge: Color(0xFF12121E),
    panelHi: Color(0xFFDDE6E9),
    panelLo: Color(0xFF4A5A6B),
    bevelDark: Color(0xFF232337),
    textDark: Color(0xFF101218),
    textLight: Color(0xFFF2F6F8),
    textDim: Color(0xFFB8C2CC),
    onButton: Color(0xFFF4F8FA),
    screenTop: Color(0xFF070A0C),
    screenMid: Color(0xFF020304),
    screenBottom: Color(0xFF000000),
    green: Color(0xFF00E200),
    greenGlow: Color(0xFF6BFF6B),
    greenDim: Color(0xFF123B14),
    teal: Color(0xFF9BE8A8),
    gold: Color(0xFFE0CD30),
    goldBright: Color(0xFFF5E27A),
    goldDark: Color(0xFF6A5A10),
    yellow: Color(0xFFEDE84A),
    red: Color(0xFFF0644A),
    orange: Color(0xFFFCB316),
    orangeDeep: Color(0xFFE8730A),
    accent: Color(0xFFE0CD30),
    accentBright: Color(0xFFF5E27A),
    blueHi: Color(0xFF5E95EA),
    blue: Color(0xFF0000C6),
    blueLo: Color(0xFF00008A),
    titleBarBorder: Color(0xFF14142A),
    titleInnerBorder: Color(0xFF0E0E1E),
    titleRule: Color(0xFFE0CD30),
    titleRuleBright: Color(0xFFF5E27A),
    ledBorderOn: Color(0xFF1C7A1C),
    ledBorderOff: Color(0xFF0A1F0A),
    menuBg: Color(0xFF22223A),
    menuBorder: Color(0xFF3A3A58),
    insetFill: Color(0xFF0B0D14),
    insetBorder: Color(0xFF05060A),
    screenBorder: Color(0xFF1D1D2D),
    buttonGradient: [
      Color(0xFFC9D2DC),
      Color(0xFFADB5C6),
      Color(0xFF8D8EA0),
      Color(0xFF66748A),
    ],
    buttonPressedGradient: [
      Color(0xFF6E7A90),
      Color(0xFF8D96A8),
      Color(0xFF7B8494),
    ],
    buttonBorder: Color(0xFF232337),
    buttonPressedBorder: Color(0xFF1A1A2C),
    windowGradient: [
      Color(0xFF3E3E62),
      Color(0xFF353554),
      Color(0xFF2A2A44),
      Color(0xFF30304E),
    ],
    titleGradient: [Color(0xFF3C3C5E), Color(0xFF30304E), Color(0xFF25253E)],
    screenGradient: [Color(0xFF070A0C), Color(0xFF020304), Color(0xFF000000)],
    seekGroove: [Color(0xFF26263F), Color(0xFF424262), Color(0xFF353554)],
    sliderGroove: [
      Color(0xFF1D1D32),
      Color(0xFF3E3E5E),
      Color(0xFF2F2F4C),
      Color(0xFF46466A),
    ],
    knobGradient: [Color(0xFFF5E27A), Color(0xFFE0CD30), Color(0xFFB89E18)],
    sliderGrooveBorder: Color(0xFF16162A),
    sliderHighlight: Color(0xFFBFCDD3),
    knobBorder: Color(0xFF4A3E10),
    knobGrip: Color(0xFF6A5A10),
    knobGripHighlight: Color(0xFFFFFBCC),
    volumeGroove: Color(0xFF15172A),
    volumeGrooveBorder: Color(0xFF3A3A58),
    mutedFill: [Color(0xFF3A3F4A), Color(0xFF5C6470)],
    seekFill: [Color(0xFF8A7414), Color(0xFFE0CD30), Color(0xFFF5E27A)],
    seekFillDisabled: [Color(0xFF3A4046), Color(0xFF5C646D)],
    spectrumColors: [
      Color(0xFF00A800),
      Color(0xFF00E200),
      Color(0xFF66F000),
      Color(0xFFE9E93C),
      Color(0xFFF5A623),
    ],
    spectrumPeak: Color(0xFFEFFFFF),
    spectrumBaseline: Color(0xFF1E7A1E),
    spectrumReflection: Color(0x331E7A1E),
    eqGrid: Color(0xFF1F7A2B),
    eqGridBright: Color(0xFF2E9B3C),
    eqCurveDisabled: Color(0xFF3F5A40),
    eqCurveDot: Color(0xFFD9FFD0),
    eqGraphBg: [Color(0xFF0C1210), Color(0xFF030505)],
    playlistBg: [Color(0xFF0A0C10), Color(0xFF020304)],
    playlistCurrent: [Color(0xFF2B2BDA), Color(0xFF0000B4)],
    playlistCurrentBorder: [Color(0xFF5E95EA), Color(0xFF000070)],
    playlistSelected: [Color(0xFF1515A6), Color(0xFF0A0A78)],
    playlistSelectedBorder: [Color(0xFF3E3ED0), Color(0xFF06064A)],
    scrollThumb: Color(0xFF8D8EA0),
    scrollTrack: Color(0xFF13131E),
    scrollBorder: Color(0xFF2A2A44),
    selectionOverlay: Color(0x332B2BDA),
    hintColor: Color(0xFF6F7682),
    appBg: [Color(0xFF24243A), Color(0xFF11111C), Color(0xFF07070D)],
    displayColor: Color(0xFF00E200),
    displayDim: Color(0xFF0E2A0E),
  );

  /// Winamp 5.9 Bento-inspired dark graphite / blue / silver palette.
  static const SkinPalette bento = SkinPalette(
    label: 'Bento',
    windowEdge: Color(0xFF08090A),
    panelHi: Color(0xFFF4F5F6),
    panelLo: Color(0xFF6E7176),
    bevelDark: Color(0xFF2A2C2F),
    textDark: Color(0xFF17191C),
    textLight: Color(0xFFECEEF1),
    textDim: Color(0xFF9CA2AA),
    onButton: Color(0xFF17191C),
    screenTop: Color(0xFF181B1F),
    screenMid: Color(0xFF0C0E11),
    screenBottom: Color(0xFF050607),
    green: Color(0xFF4FA3E8),
    greenGlow: Color(0xFF9FD4FF),
    greenDim: Color(0xFF1D3A52),
    teal: Color(0xFFC3CBD4),
    gold: Color(0xFFC6CBD1),
    goldBright: Color(0xFFF4F6F8),
    goldDark: Color(0xFF565A60),
    yellow: Color(0xFFE6E9EC),
    red: Color(0xFFF0644A),
    orange: Color(0xFFFF9A1F),
    orangeDeep: Color(0xFFE8730A),
    accent: Color(0xFF4FA3E8),
    accentBright: Color(0xFF9FD4FF),
    blueHi: Color(0xFF6FB3EE),
    blue: Color(0xFF2E6EA8),
    blueLo: Color(0xFF163D63),
    titleBarBorder: Color(0xFF101113),
    titleInnerBorder: Color(0xFF0B0C0E),
    titleRule: Color(0xFF4FA3E8),
    titleRuleBright: Color(0xFF9FD4FF),
    ledBorderOn: Color(0xFF2C5F8A),
    ledBorderOff: Color(0xFF0B1A2A),
    menuBg: Color(0xFF1E2023),
    menuBorder: Color(0xFF3C4046),
    insetFill: Color(0xFF101215),
    insetBorder: Color(0xFF2A2D31),
    screenBorder: Color(0xFF2B2E33),
    buttonGradient: [
      Color(0xFFFFFFFF),
      Color(0xFFE6E8EB),
      Color(0xFFC4C7CC),
      Color(0xFFA6AAB0),
    ],
    buttonPressedGradient: [
      Color(0xFF7F8B99),
      Color(0xFFA9B4C0),
      Color(0xFF8E99A6),
    ],
    buttonBorder: Color(0xFF787C82),
    buttonPressedBorder: Color(0xFF4C5866),
    windowGradient: [
      Color(0xFF383B40),
      Color(0xFF282A2E),
      Color(0xFF1C1E21),
      Color(0xFF232529),
    ],
    titleGradient: [Color(0xFF3D4045), Color(0xFF26282C), Color(0xFF1B1D20)],
    screenGradient: [Color(0xFF181B1F), Color(0xFF0C0E11), Color(0xFF050607)],
    seekGroove: [Color(0xFF33363B), Color(0xFF555A62), Color(0xFF464A51)],
    sliderGroove: [
      Color(0xFF26292D),
      Color(0xFF4E525A),
      Color(0xFF3B3E44),
      Color(0xFF5A5F67),
    ],
    knobGradient: [Color(0xFFF6F7F9), Color(0xFFD4D8DD), Color(0xFFB2B7BE)],
    sliderGrooveBorder: Color(0xFF26292D),
    sliderHighlight: Color(0xFFF3F5F7),
    knobBorder: Color(0xFF4B4F57),
    knobGrip: Color(0xFF545961),
    knobGripHighlight: Color(0xFFFFFFFF),
    volumeGroove: Color(0xFF15181B),
    volumeGrooveBorder: Color(0xFF3A3E44),
    mutedFill: [Color(0xFF4A4F56), Color(0xFF6A7078)],
    seekFill: [Color(0xFF163D63), Color(0xFF4FA3E8), Color(0xFF9FD4FF)],
    seekFillDisabled: [Color(0xFF3A4046), Color(0xFF5C646D)],
    spectrumColors: [
      Color(0xFF8D98A6),
      Color(0xFFC9D0D8),
      Color(0xFFF0F3F6),
      Color(0xFF9FD4FF),
      Color(0xFF4FA3E8),
    ],
    spectrumPeak: Color(0xFFBFE3FF),
    spectrumBaseline: Color(0xFF3B6A94),
    spectrumReflection: Color(0x333B6A94),
    eqGrid: Color(0xFF24455E),
    eqGridBright: Color(0xFF356A8C),
    eqCurveDisabled: Color(0xFF3F4F5C),
    eqCurveDot: Color(0xFFD6EBFF),
    eqGraphBg: [Color(0xFF0E1013), Color(0xFF040506)],
    playlistBg: [Color(0xFF0B0E0F), Color(0xFF040506)],
    playlistCurrent: [Color(0xFF3D82C4), Color(0xFF1F4F80)],
    playlistCurrentBorder: [Color(0xFF6FB3EE), Color(0xFF12314F)],
    playlistSelected: [Color(0xFF24486B), Color(0xFF16304A)],
    playlistSelectedBorder: [Color(0xFF3C6A94), Color(0xFF0D1F30)],
    scrollThumb: Color(0xFF9BA0A8),
    scrollTrack: Color(0xFF15181B),
    scrollBorder: Color(0xFF2C3034),
    selectionOverlay: Color(0x332F55FF),
    hintColor: Color(0xFF555B63),
    appBg: [Color(0xFF24262A), Color(0xFF111214), Color(0xFF08090A)],
    displayColor: Color(0xFFF4F6F8),
    displayDim: Color(0xFF14181A),
  );
}

/// Active theme tokens. The original NeoAmp-inspired palette is the default;
/// the Bento palette is available as an option.
class Skin {
  Skin._();

  static AppTheme theme = AppTheme.original;
  static SkinPalette _p = SkinPalette.original;

  static SkinPalette get palette => _p;

  static void applyTheme(AppTheme t) {
    theme = t;
    _p = t == AppTheme.original ? SkinPalette.original : SkinPalette.bento;
  }

  // Frame / bevel
  static Color get windowEdge => _p.windowEdge;
  static Color get panelHi => _p.panelHi;
  static Color get panelLo => _p.panelLo;
  static Color get bevelDark => _p.bevelDark;

  // Text
  static Color get textDark => _p.textDark;
  static Color get textLight => _p.textLight;
  static Color get textDim => _p.textDim;
  static Color get onButton => _p.onButton;

  // Display
  static Color get screenTop => _p.screenTop;
  static Color get screenMid => _p.screenMid;
  static Color get screenBottom => _p.screenBottom;

  // Accents
  static Color get green => _p.green;
  static Color get greenGlow => _p.greenGlow;
  static Color get greenDim => _p.greenDim;
  static Color get teal => _p.teal;
  static Color get gold => _p.gold;
  static Color get goldBright => _p.goldBright;
  static Color get goldDark => _p.goldDark;
  static Color get yellow => _p.yellow;
  static Color get red => _p.red;
  static Color get orange => _p.orange;
  static Color get orangeDeep => _p.orangeDeep;
  static Color get accent => _p.accent;
  static Color get accentBright => _p.accentBright;

  // Playlist selection
  static Color get blueHi => _p.blueHi;
  static Color get blue => _p.blue;
  static Color get blueLo => _p.blueLo;

  // Extra tokens
  static Color get titleBarBorder => _p.titleBarBorder;
  static Color get titleInnerBorder => _p.titleInnerBorder;
  static Color get titleRule => _p.titleRule;
  static Color get titleRuleBright => _p.titleRuleBright;
  static Color get ledBorderOn => _p.ledBorderOn;
  static Color get ledBorderOff => _p.ledBorderOff;
  static Color get menuBg => _p.menuBg;
  static Color get menuBorder => _p.menuBorder;
  static Color get insetFill => _p.insetFill;
  static Color get insetBorder => _p.insetBorder;
  static Color get screenBorder => _p.screenBorder;
  static Color get buttonBorder => _p.buttonBorder;
  static Color get buttonPressedBorder => _p.buttonPressedBorder;
  static Color get sliderGrooveBorder => _p.sliderGrooveBorder;
  static Color get sliderHighlight => _p.sliderHighlight;
  static Color get knobBorder => _p.knobBorder;
  static Color get knobGrip => _p.knobGrip;
  static Color get knobGripHighlight => _p.knobGripHighlight;
  static Color get volumeGroove => _p.volumeGroove;
  static Color get volumeGrooveBorder => _p.volumeGrooveBorder;
  static Color get spectrumPeak => _p.spectrumPeak;
  static Color get spectrumBaseline => _p.spectrumBaseline;
  static Color get spectrumReflection => _p.spectrumReflection;
  static Color get eqGrid => _p.eqGrid;
  static Color get eqGridBright => _p.eqGridBright;
  static Color get eqCurveDisabled => _p.eqCurveDisabled;
  static Color get eqCurveDot => _p.eqCurveDot;
  static Color get scrollThumb => _p.scrollThumb;
  static Color get scrollTrack => _p.scrollTrack;
  static Color get scrollBorder => _p.scrollBorder;
  static Color get selectionOverlay => _p.selectionOverlay;
  static Color get hintColor => _p.hintColor;
  static Color get displayColor => _p.displayColor;
  static Color get displayDim => _p.displayDim;
  static List<Color> get buttonGradient => _p.buttonGradient;
  static List<Color> get buttonPressedGradient => _p.buttonPressedGradient;
  static LinearGradient get windowGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: _p.windowGradient,
    stops: const [0.0, 0.28, 0.8, 1.0],
  );
  static LinearGradient get titleGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: _p.titleGradient,
    stops: const [0.0, 0.5, 1.0],
  );
  static LinearGradient get screenGradient => LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: _p.screenGradient,
    stops: const [0.0, 0.55, 1.0],
  );
  static List<Color> get seekGroove => _p.seekGroove;
  static List<Color> get sliderGroove => _p.sliderGroove;
  static List<Color> get knobGradient => _p.knobGradient;
  static List<Color> get mutedFill => _p.mutedFill;
  static List<Color> get seekFill => _p.seekFill;
  static List<Color> get seekFillDisabled => _p.seekFillDisabled;
  static List<Color> get spectrumColors => _p.spectrumColors;
  static List<Color> get eqGraphBg => _p.eqGraphBg;
  static List<Color> get playlistBg => _p.playlistBg;
  static List<Color> get playlistCurrent => _p.playlistCurrent;
  static List<Color> get playlistCurrentBorder => _p.playlistCurrentBorder;
  static List<Color> get playlistSelected => _p.playlistSelected;
  static List<Color> get playlistSelectedBorder => _p.playlistSelectedBorder;
  static List<Color> get appBg => _p.appBg;
}

/// Raised button surface (rounded glossy bevel).
BoxDecoration raisedDecoration({bool pressed = false}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(4),
    gradient: LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: pressed ? Skin.buttonPressedGradient : Skin.buttonGradient,
      stops: pressed ? const [0.0, 0.5, 1.0] : const [0.0, 0.18, 0.72, 1.0],
    ),
    border: Border.all(
      color: pressed ? Skin.buttonPressedBorder : Skin.buttonBorder,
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
    color: gradient == null ? (color ?? Skin.insetFill) : null,
    gradient: gradient,
    border: Border.all(color: Skin.insetBorder, width: 1),
  );
}

/// Black screen surface with a crisp inner border.
BoxDecoration screenDecoration({double radius = 6}) {
  return BoxDecoration(
    borderRadius: BorderRadius.circular(radius),
    gradient: Skin.screenGradient,
    border: Border.all(color: Skin.screenBorder, width: 1.5),
    boxShadow: const [
      BoxShadow(color: Color(0x66000000), blurRadius: 3, offset: Offset(0, 1)),
    ],
  );
}

/// Common text styles for the active skin.
class SkinText {
  SkinText._();

  static TextStyle get base => TextStyle(
    fontFamily: 'BarlowSemiCondensed',
    color: Skin.textDark,
    height: 1.0,
  );

  static TextStyle button([double size = 14]) => base.copyWith(
    fontSize: size,
    fontWeight: FontWeight.w800,
    letterSpacing: 0.3,
    color: Skin.onButton,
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
