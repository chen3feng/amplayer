import 'package:flutter/material.dart';

/// Selectable colour schemes. [original] reproduces the NeoAmp / Winamp3-style
/// indigo panels, steel buttons, green LCD and gold faders; [bento] is the
/// dark graphite Winamp 5.9 Bento palette; [modern] uses the Winamp 5 Modern
/// silver / blue LCD / orange accent palette.
enum AppTheme { original, bento, modern }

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
  final Color spectrumBackground;
  final Color eqGrid, eqGridBright, eqCurveDisabled, eqCurveDot;
  final List<Color> eqGraphBg;
  final List<Color> playlistBg;
  final List<Color> playlistCurrent, playlistCurrentBorder;
  final List<Color> playlistSelected, playlistSelectedBorder;
  final Color playlistText, playlistCurrentText, playlistTextDim;
  final Color scrollThumb, scrollTrack, scrollBorder;
  final Color selectionOverlay, selectionText, hintColor;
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
    required this.spectrumBackground,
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
    required this.playlistText,
    required this.playlistCurrentText,
    required this.playlistTextDim,
    required this.scrollThumb,
    required this.scrollTrack,
    required this.scrollBorder,
    required this.selectionOverlay,
    required this.selectionText,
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
    onButton: Color(0xFF182033),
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
      Color(0xFFC9D4DC),
      Color(0xFFBDCED6),
      Color(0xFFA8BBC7),
      Color(0xFF97A8B9),
    ],
    buttonPressedGradient: [
      Color(0xFF8C9CAA),
      Color(0xFF7B8C9C),
      Color(0xFF6E7F90),
    ],
    buttonBorder: Color(0xFF4A5A6B),
    buttonPressedBorder: Color(0xFF141826),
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
    spectrumBackground: Color(0x00000000),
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
    playlistText: Color(0xFFF2F6F8),
    playlistCurrentText: Color(0xFFFFFFFF),
    playlistTextDim: Color(0xFFB8C2CC),
    scrollThumb: Color(0xFF8D8EA0),
    scrollTrack: Color(0xFF13131E),
    scrollBorder: Color(0xFF2A2A44),
    selectionOverlay: Color(0x332B2BDA),
    selectionText: Color(0xFFFFFFFF),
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
    spectrumBackground: Color(0x00000000),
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
    playlistText: Color(0xFFECEEF1),
    playlistCurrentText: Color(0xFFFFFFFF),
    playlistTextDim: Color(0xFF9CA2AA),
    scrollThumb: Color(0xFF9BA0A8),
    scrollTrack: Color(0xFF15181B),
    scrollBorder: Color(0xFF2C3034),
    selectionOverlay: Color(0x332F55FF),
    selectionText: Color(0xFFFFFFFF),
    hintColor: Color(0xFF555B63),
    appBg: [Color(0xFF24262A), Color(0xFF111214), Color(0xFF08090A)],
    displayColor: Color(0xFFF4F6F8),
    displayDim: Color(0xFF14181A),
  );

  /// Winamp 5 Modern-inspired silver / blue LCD / orange accent palette.
  static const SkinPalette modern = SkinPalette(
    label: 'Modern',
    windowEdge: Color(0xFF6E7781),
    panelHi: Color(0xFFFFFFFF),
    panelLo: Color(0xFF7A838D),
    bevelDark: Color(0xFF8A939D),
    textDark: Color(0xFF1A2026),
    textLight: Color(0xFF1E252C),
    textDim: Color(0xFF56616C),
    onButton: Color(0xFF1F262D),
    screenTop: Color(0xFF123A78),
    screenMid: Color(0xFF0A2552),
    screenBottom: Color(0xFF061A3D),
    green: Color(0xFFFF7A00),
    greenGlow: Color(0xFFFFB15C),
    greenDim: Color(0xFF8A4200),
    teal: Color(0xFF2D7FF9),
    gold: Color(0xFFFF7A00),
    goldBright: Color(0xFFFFA64D),
    goldDark: Color(0xFF9A4A00),
    yellow: Color(0xFFFFB347),
    red: Color(0xFFE5484D),
    orange: Color(0xFFFF7A00),
    orangeDeep: Color(0xFFD95F00),
    accent: Color(0xFF2D7FF9),
    accentBright: Color(0xFF7FBBFF),
    blueHi: Color(0xFF5FA8FF),
    blue: Color(0xFF2D7FF9),
    blueLo: Color(0xFF1B5FCC),
    titleBarBorder: Color(0xFF7A848E),
    titleInnerBorder: Color(0xFFA8B1BA),
    titleRule: Color(0xFF2D7FF9),
    titleRuleBright: Color(0xFF7FBBFF),
    ledBorderOn: Color(0xFFB35600),
    ledBorderOff: Color(0xFF8A949E),
    menuBg: Color(0xFFF3F5F7),
    menuBorder: Color(0xFF9AA4AE),
    insetFill: Color(0xFFF2F4F6),
    insetBorder: Color(0xFF8F99A3),
    screenBorder: Color(0xFF6B7580),
    buttonGradient: [
      Color(0xFFFFFFFF),
      Color(0xFFE8ECF0),
      Color(0xFFCDD3DA),
      Color(0xFFAFB7C0),
    ],
    buttonPressedGradient: [
      Color(0xFF9AA4AE),
      Color(0xFFBCC4CC),
      Color(0xFFA4AEB8),
    ],
    buttonBorder: Color(0xFF6F7983),
    buttonPressedBorder: Color(0xFF525C66),
    windowGradient: [
      Color(0xFFE6EAEE),
      Color(0xFFD3D9DF),
      Color(0xFFC1C8D0),
      Color(0xFFCCD2D9),
    ],
    titleGradient: [Color(0xFFEDF0F3), Color(0xFFD7DDE3), Color(0xFFC3CAD2)],
    screenGradient: [Color(0xFF123A78), Color(0xFF0A2552), Color(0xFF061A3D)],
    seekGroove: [Color(0xFFB9C1C9), Color(0xFFD9DFE4), Color(0xFFC7CED6)],
    sliderGroove: [
      Color(0xFF9FA8B2),
      Color(0xFFDCE1E6),
      Color(0xFFC2C9D1),
      Color(0xFFEEF1F4),
    ],
    knobGradient: [Color(0xFFFFFFFF), Color(0xFFDDE3E9), Color(0xFFAAB3BC)],
    sliderGrooveBorder: Color(0xFF7E8892),
    sliderHighlight: Color(0xFFFFFFFF),
    knobBorder: Color(0xFF6E7882),
    knobGrip: Color(0xFF5A646E),
    knobGripHighlight: Color(0xFFFFFFFF),
    volumeGroove: Color(0xFF9FA8B2),
    volumeGrooveBorder: Color(0xFF7A848E),
    mutedFill: [Color(0xFF9AA3AD), Color(0xFFC1C8CF)],
    seekFill: [Color(0xFF1B5FCC), Color(0xFF2D7FF9), Color(0xFF7FBBFF)],
    seekFillDisabled: [Color(0xFF9AA4AE), Color(0xFFC1C8CF)],
    spectrumColors: [
      Color(0xFF2D7FF9),
      Color(0xFF5FA8FF),
      Color(0xFF9CCBFF),
      Color(0xFFFFC266),
      Color(0xFFFF7A00),
    ],
    spectrumPeak: Color(0xFFFFFFFF),
    spectrumBaseline: Color(0xFF2D7FF9),
    spectrumReflection: Color(0x332D7FF9),
    spectrumBackground: Color(0x00000000),
    eqGrid: Color(0xFF1E4E8A),
    eqGridBright: Color(0xFF2D6FC4),
    eqCurveDisabled: Color(0xFF4B6482),
    eqCurveDot: Color(0xFFEAF3FF),
    eqGraphBg: [Color(0xFF0A1F40), Color(0xFF041126)],
    playlistBg: [Color(0xFFF7F9FB), Color(0xFFE9EDF1)],
    playlistCurrent: [Color(0xFF2D7FF9), Color(0xFF1B5FCC)],
    playlistCurrentBorder: [Color(0xFF8FC1FF), Color(0xFF12428F)],
    playlistSelected: [Color(0xFFD6E7FF), Color(0xFFB4D2FF)],
    playlistSelectedBorder: [Color(0xFF7FB2F5), Color(0xFF5C8FD6)],
    playlistText: Color(0xFF1E252C),
    playlistCurrentText: Color(0xFFFFFFFF),
    playlistTextDim: Color(0xFF56616C),
    scrollThumb: Color(0xFF9AA4AE),
    scrollTrack: Color(0xFFD5DBE1),
    scrollBorder: Color(0xFF9AA4AE),
    selectionOverlay: Color(0x332D7FF9),
    selectionText: Color(0xFF1A2026),
    hintColor: Color(0xFF6B7681),
    appBg: [Color(0xFFD7DDE4), Color(0xFFBCC5CE), Color(0xFFA9B3BE)],
    displayColor: Color(0xFFD6ECFF),
    displayDim: Color(0xFF1B3A63),
  );

  /// Token names whose values are lists of colours, mapped to the exact number
  /// of colours each one requires.
  static const Map<String, int> listTokenLengths = {
    'buttonGradient': 4,
    'buttonPressedGradient': 3,
    'windowGradient': 4,
    'titleGradient': 3,
    'screenGradient': 3,
    'seekGroove': 3,
    'sliderGroove': 4,
    'knobGradient': 3,
    'mutedFill': 2,
    'seekFill': 3,
    'seekFillDisabled': 2,
    'spectrumColors': 5,
    'eqGraphBg': 2,
    'playlistBg': 2,
    'playlistCurrent': 2,
    'playlistCurrentBorder': 2,
    'playlistSelected': 2,
    'playlistSelectedBorder': 2,
    'appBg': 3,
  };

  /// All single-colour token names (everything except [listTokenLengths]).
  static const List<String> colorTokenNames = [
    'windowEdge',
    'panelHi',
    'panelLo',
    'bevelDark',
    'textDark',
    'textLight',
    'textDim',
    'onButton',
    'screenTop',
    'screenMid',
    'screenBottom',
    'green',
    'greenGlow',
    'greenDim',
    'teal',
    'gold',
    'goldBright',
    'goldDark',
    'yellow',
    'red',
    'orange',
    'orangeDeep',
    'accent',
    'accentBright',
    'blueHi',
    'blue',
    'blueLo',
    'titleBarBorder',
    'titleInnerBorder',
    'titleRule',
    'titleRuleBright',
    'ledBorderOn',
    'ledBorderOff',
    'menuBg',
    'menuBorder',
    'insetFill',
    'insetBorder',
    'screenBorder',
    'buttonBorder',
    'buttonPressedBorder',
    'sliderGrooveBorder',
    'sliderHighlight',
    'knobBorder',
    'knobGrip',
    'knobGripHighlight',
    'volumeGroove',
    'volumeGrooveBorder',
    'spectrumPeak',
    'spectrumBaseline',
    'spectrumReflection',
    'spectrumBackground',
    'eqGrid',
    'eqGridBright',
    'eqCurveDisabled',
    'eqCurveDot',
    'scrollThumb',
    'scrollTrack',
    'scrollBorder',
    'selectionOverlay',
    'selectionText',
    'hintColor',
    'displayColor',
    'displayDim',
    'playlistText',
    'playlistCurrentText',
    'playlistTextDim',
  ];

  /// Every valid token name, singles first then lists.
  static Iterable<String> get allTokenNames sync* {
    yield* colorTokenNames;
    yield* listTokenLengths.keys;
  }

  /// Snapshot of all colour tokens, keyed by token name.
  Map<String, Object> toTokenMap() => {
    'windowEdge': windowEdge,
    'panelHi': panelHi,
    'panelLo': panelLo,
    'bevelDark': bevelDark,
    'textDark': textDark,
    'textLight': textLight,
    'textDim': textDim,
    'onButton': onButton,
    'screenTop': screenTop,
    'screenMid': screenMid,
    'screenBottom': screenBottom,
    'green': green,
    'greenGlow': greenGlow,
    'greenDim': greenDim,
    'teal': teal,
    'gold': gold,
    'goldBright': goldBright,
    'goldDark': goldDark,
    'yellow': yellow,
    'red': red,
    'orange': orange,
    'orangeDeep': orangeDeep,
    'accent': accent,
    'accentBright': accentBright,
    'blueHi': blueHi,
    'blue': blue,
    'blueLo': blueLo,
    'titleBarBorder': titleBarBorder,
    'titleInnerBorder': titleInnerBorder,
    'titleRule': titleRule,
    'titleRuleBright': titleRuleBright,
    'ledBorderOn': ledBorderOn,
    'ledBorderOff': ledBorderOff,
    'menuBg': menuBg,
    'menuBorder': menuBorder,
    'insetFill': insetFill,
    'insetBorder': insetBorder,
    'screenBorder': screenBorder,
    'buttonGradient': buttonGradient,
    'buttonPressedGradient': buttonPressedGradient,
    'buttonBorder': buttonBorder,
    'buttonPressedBorder': buttonPressedBorder,
    'windowGradient': windowGradient,
    'titleGradient': titleGradient,
    'screenGradient': screenGradient,
    'seekGroove': seekGroove,
    'sliderGroove': sliderGroove,
    'knobGradient': knobGradient,
    'sliderGrooveBorder': sliderGrooveBorder,
    'sliderHighlight': sliderHighlight,
    'knobBorder': knobBorder,
    'knobGrip': knobGrip,
    'knobGripHighlight': knobGripHighlight,
    'volumeGroove': volumeGroove,
    'volumeGrooveBorder': volumeGrooveBorder,
    'mutedFill': mutedFill,
    'seekFill': seekFill,
    'seekFillDisabled': seekFillDisabled,
    'spectrumColors': spectrumColors,
    'spectrumPeak': spectrumPeak,
    'spectrumBaseline': spectrumBaseline,
    'spectrumReflection': spectrumReflection,
    'spectrumBackground': spectrumBackground,
    'eqGrid': eqGrid,
    'eqGridBright': eqGridBright,
    'eqCurveDisabled': eqCurveDisabled,
    'eqCurveDot': eqCurveDot,
    'eqGraphBg': eqGraphBg,
    'playlistBg': playlistBg,
    'playlistCurrent': playlistCurrent,
    'playlistCurrentBorder': playlistCurrentBorder,
    'playlistSelected': playlistSelected,
    'playlistSelectedBorder': playlistSelectedBorder,
    'playlistText': playlistText,
    'playlistCurrentText': playlistCurrentText,
    'playlistTextDim': playlistTextDim,
    'scrollThumb': scrollThumb,
    'scrollTrack': scrollTrack,
    'scrollBorder': scrollBorder,
    'selectionOverlay': selectionOverlay,
    'selectionText': selectionText,
    'hintColor': hintColor,
    'appBg': appBg,
    'displayColor': displayColor,
    'displayDim': displayDim,
  };

  /// Builds a palette from a complete [toTokenMap] snapshot.
  factory SkinPalette.fromTokenMap(String label, Map<String, Object> tokens) {
    Color c(String key) => tokens[key] as Color;
    List<Color> l(String key) => (tokens[key] as List).cast<Color>();
    return SkinPalette(
      label: label,
      windowEdge: c('windowEdge'),
      panelHi: c('panelHi'),
      panelLo: c('panelLo'),
      bevelDark: c('bevelDark'),
      textDark: c('textDark'),
      textLight: c('textLight'),
      textDim: c('textDim'),
      onButton: c('onButton'),
      screenTop: c('screenTop'),
      screenMid: c('screenMid'),
      screenBottom: c('screenBottom'),
      green: c('green'),
      greenGlow: c('greenGlow'),
      greenDim: c('greenDim'),
      teal: c('teal'),
      gold: c('gold'),
      goldBright: c('goldBright'),
      goldDark: c('goldDark'),
      yellow: c('yellow'),
      red: c('red'),
      orange: c('orange'),
      orangeDeep: c('orangeDeep'),
      accent: c('accent'),
      accentBright: c('accentBright'),
      blueHi: c('blueHi'),
      blue: c('blue'),
      blueLo: c('blueLo'),
      titleBarBorder: c('titleBarBorder'),
      titleInnerBorder: c('titleInnerBorder'),
      titleRule: c('titleRule'),
      titleRuleBright: c('titleRuleBright'),
      ledBorderOn: c('ledBorderOn'),
      ledBorderOff: c('ledBorderOff'),
      menuBg: c('menuBg'),
      menuBorder: c('menuBorder'),
      insetFill: c('insetFill'),
      insetBorder: c('insetBorder'),
      screenBorder: c('screenBorder'),
      buttonGradient: l('buttonGradient'),
      buttonPressedGradient: l('buttonPressedGradient'),
      buttonBorder: c('buttonBorder'),
      buttonPressedBorder: c('buttonPressedBorder'),
      windowGradient: l('windowGradient'),
      titleGradient: l('titleGradient'),
      screenGradient: l('screenGradient'),
      seekGroove: l('seekGroove'),
      sliderGroove: l('sliderGroove'),
      knobGradient: l('knobGradient'),
      sliderGrooveBorder: c('sliderGrooveBorder'),
      sliderHighlight: c('sliderHighlight'),
      knobBorder: c('knobBorder'),
      knobGrip: c('knobGrip'),
      knobGripHighlight: c('knobGripHighlight'),
      volumeGroove: c('volumeGroove'),
      volumeGrooveBorder: c('volumeGrooveBorder'),
      mutedFill: l('mutedFill'),
      seekFill: l('seekFill'),
      seekFillDisabled: l('seekFillDisabled'),
      spectrumColors: l('spectrumColors'),
      spectrumPeak: c('spectrumPeak'),
      spectrumBaseline: c('spectrumBaseline'),
      spectrumReflection: c('spectrumReflection'),
      spectrumBackground: c('spectrumBackground'),
      eqGrid: c('eqGrid'),
      eqGridBright: c('eqGridBright'),
      eqCurveDisabled: c('eqCurveDisabled'),
      eqCurveDot: c('eqCurveDot'),
      eqGraphBg: l('eqGraphBg'),
      playlistBg: l('playlistBg'),
      playlistCurrent: l('playlistCurrent'),
      playlistCurrentBorder: l('playlistCurrentBorder'),
      playlistSelected: l('playlistSelected'),
      playlistSelectedBorder: l('playlistSelectedBorder'),
      playlistText: c('playlistText'),
      playlistCurrentText: c('playlistCurrentText'),
      playlistTextDim: c('playlistTextDim'),
      scrollThumb: c('scrollThumb'),
      scrollTrack: c('scrollTrack'),
      scrollBorder: c('scrollBorder'),
      selectionOverlay: c('selectionOverlay'),
      selectionText: c('selectionText'),
      hintColor: c('hintColor'),
      appBg: l('appBg'),
      displayColor: c('displayColor'),
      displayDim: c('displayDim'),
    );
  }

  /// Returns a copy of this palette with [overrides] applied.
  SkinPalette withOverrides(Map<String, Object> overrides, {String? label}) =>
      SkinPalette.fromTokenMap(label ?? this.label, {
        ...toTokenMap(),
        ...overrides,
      });
}

/// Visual treatment applied on top of a [SkinPalette].
enum SkinStyleKind { classic, glossy, modern }

/// One complete theme: a palette plus the surface style that renders it.
///
/// Built-in themes have [builtIn] set and use their enum name as [key].
/// Custom themes loaded from JSON skins (`json:<id>`) or `.wsz` files
/// (`wsz:<path>`) have a null [builtIn] and carry their [source] location.
class SkinTheme {
  final String key;
  final AppTheme? builtIn;
  final String label;
  final SkinPalette palette;
  final SkinStyle style;
  final String? source;

  const SkinTheme(
    this.key,
    this.label,
    this.palette,
    this.style, {
    this.builtIn,
    this.source,
  });

  bool get isBuiltIn => builtIn != null;

  static const original = SkinTheme(
    'original',
    'Original',
    SkinPalette.original,
    SkinStyle.classic,
    builtIn: AppTheme.original,
  );
  static const bento = SkinTheme(
    'bento',
    'Bento',
    SkinPalette.bento,
    SkinStyle.glossy,
    builtIn: AppTheme.bento,
  );
  static const modern = SkinTheme(
    'modern',
    'Modern',
    SkinPalette.modern,
    SkinStyle.modern,
    builtIn: AppTheme.modern,
  );

  static const List<SkinTheme> all = [original, bento, modern];

  static SkinTheme of(AppTheme id) => switch (id) {
    AppTheme.original => original,
    AppTheme.bento => bento,
    AppTheme.modern => modern,
  };
}

/// Hard-edged bevel surface used by the classic Winamp-style theme.
enum BevelSurface { raised, inset, screen, window, titleBar, titleInner }

/// Paints a hard 1px bevel: outer border, then a light/dark inner edge.
/// When [inset] or [pressed] is true the highlight and shadow swap sides.
/// Supplying [borderTopLeft] / [borderBottomRight] gives the outer border its
/// own raised bevel (lit top/left, shadowed bottom/right) like Winamp's
/// classic buttons.
void paintHardSurface(
  Canvas canvas,
  Rect rect, {
  Color? color,
  Gradient? gradient,
  required Color border,
  Color? borderTopLeft,
  Color? borderBottomRight,
  required Color highlight,
  required Color shadow,
  bool inset = false,
  bool pressed = false,
  bool dropShadow = false,
  double dropOffset = 1,
  double radius = 0,
}) {
  if (rect.width <= 0 || rect.height <= 0) return;
  if (dropShadow && !pressed) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        rect.shift(Offset(dropOffset, dropOffset)),
        Radius.circular(radius),
      ),
      Paint()..color = const Color(0x66000000),
    );
  }
  final rrect = RRect.fromRectAndRadius(rect, Radius.circular(radius));
  final fill = Paint()..isAntiAlias = false;
  if (gradient != null) {
    fill.shader = gradient.createShader(rect);
  } else {
    fill.color = color ?? const Color(0xFF000000);
  }
  canvas.drawRRect(rrect, fill);

  if (radius == 0 && (borderTopLeft != null || borderBottomRight != null)) {
    final tl = borderTopLeft ?? border;
    final br = borderBottomRight ?? border;
    final edge = Paint()..isAntiAlias = false;
    // Draw the shadowed edges first so the lit top/left wins the corners.
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.bottom - 1, rect.width, 1),
      edge..color = br,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.right - 1, rect.top, 1, rect.height),
      edge..color = br,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, rect.width, 1),
      edge..color = tl,
    );
    canvas.drawRect(
      Rect.fromLTWH(rect.left, rect.top, 1, rect.height),
      edge..color = tl,
    );
  } else {
    canvas.drawRRect(
      rrect.deflate(0.5),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = border
        ..isAntiAlias = false,
    );
  }

  final inner = rect.deflate(1.0);
  if (inner.width < 2 || inner.height < 2) return;
  final flip = inset || pressed;
  final topLeft = Paint()
    ..color = flip ? shadow : highlight
    ..strokeWidth = 1
    ..isAntiAlias = false;
  final bottomRight = Paint()
    ..color = flip ? highlight : shadow
    ..strokeWidth = 1
    ..isAntiAlias = false;
  final l = inner.left + 0.5;
  final t = inner.top + 0.5;
  final r = inner.right - 0.5;
  final b = inner.bottom - 0.5;
  canvas.drawLine(Offset(l, t), Offset(r, t), topLeft);
  canvas.drawLine(Offset(l, t), Offset(l, b), topLeft);
  canvas.drawLine(Offset(l, b), Offset(r, b), bottomRight);
  canvas.drawLine(Offset(r, t), Offset(r, b), bottomRight);
}

/// [Decoration] backed by [paintHardSurface].
class BevelDecoration extends Decoration {
  final SkinPalette palette;
  final BevelSurface surface;
  final bool pressed;
  final Color? color;
  final Gradient? gradient;

  const BevelDecoration({
    required this.palette,
    required this.surface,
    this.pressed = false,
    this.color,
    this.gradient,
  });

  @override
  EdgeInsetsGeometry get padding => switch (surface) {
    BevelSurface.screen => const EdgeInsets.all(1.5),
    BevelSurface.window => const EdgeInsets.all(2),
    _ => const EdgeInsets.all(1),
  };

  @override
  BoxPainter createBoxPainter([VoidCallback? onChanged]) =>
      _BevelBoxPainter(this);

  @override
  Path getClipPath(Rect rect, TextDirection textDirection) =>
      Path()..addRect(rect);

  @override
  bool operator ==(Object other) =>
      other is BevelDecoration &&
      other.palette == palette &&
      other.surface == surface &&
      other.pressed == pressed &&
      other.color == color &&
      other.gradient == gradient;

  @override
  int get hashCode => Object.hash(palette, surface, pressed, color, gradient);
}

class _BevelBoxPainter extends BoxPainter {
  final BevelDecoration d;

  _BevelBoxPainter(this.d);

  @override
  void paint(Canvas canvas, Offset offset, ImageConfiguration configuration) {
    final size = configuration.size;
    if (size == null || size.isEmpty) return;
    final rect = offset & size;
    final p = d.palette;
    switch (d.surface) {
      case BevelSurface.raised:
        final bright = Color.lerp(p.panelHi, Colors.white, 0.75)!;
        final edge = Color.lerp(p.panelLo, p.sliderHighlight, 0.82)!;
        final mid = Color.lerp(p.buttonGradient[2], p.panelLo, 0.5)!;
        paintHardSurface(
          canvas,
          rect,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: d.pressed ? p.buttonPressedGradient : p.buttonGradient,
            stops: d.pressed
                ? const [0.0, 0.5, 1.0]
                : const [0.0, 0.18, 0.72, 1.0],
          ),
          border: d.pressed ? p.buttonPressedBorder : p.buttonBorder,
          borderTopLeft: d.pressed ? p.panelLo : edge,
          borderBottomRight: d.pressed ? edge : p.panelLo,
          highlight: d.pressed ? edge : bright,
          shadow: d.pressed ? p.bevelDark : mid,
          pressed: d.pressed,
          dropShadow: true,
        );
        break;
      case BevelSurface.inset:
        paintHardSurface(
          canvas,
          rect,
          color: d.color ?? p.insetFill,
          gradient: d.gradient,
          border: p.insetBorder,
          highlight: p.sliderHighlight.withValues(alpha: 0.9),
          shadow: p.windowEdge,
          inset: true,
        );
        break;
      case BevelSurface.screen:
        paintHardSurface(
          canvas,
          rect,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.screenGradient,
            stops: const [0.0, 0.55, 1.0],
          ),
          border: p.windowEdge,
          highlight: p.sliderHighlight.withValues(alpha: 0.65),
          shadow: p.windowEdge,
          inset: true,
        );
        break;
      case BevelSurface.window:
        paintHardSurface(
          canvas,
          rect,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.windowGradient,
            stops: const [0.0, 0.28, 0.8, 1.0],
          ),
          border: p.windowEdge,
          highlight: p.sliderHighlight.withValues(alpha: 0.65),
          shadow: p.bevelDark,
          dropShadow: true,
          dropOffset: 2,
        );
        break;
      case BevelSurface.titleBar:
        paintHardSurface(
          canvas,
          rect,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.titleGradient,
            stops: const [0.0, 0.5, 1.0],
          ),
          border: p.titleBarBorder,
          highlight: p.sliderHighlight.withValues(alpha: 0.55),
          shadow: p.windowEdge,
        );
        break;
      case BevelSurface.titleInner:
        paintHardSurface(
          canvas,
          rect,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: p.titleGradient,
            stops: const [0.0, 0.5, 1.0],
          ),
          border: p.titleInnerBorder,
          highlight: p.sliderHighlight.withValues(alpha: 0.45),
          shadow: p.bevelDark,
          inset: true,
        );
        break;
    }
  }
}

/// Surface treatment for a theme. Palettes supply colours; styles decide how
/// buttons, panels and controls use them.
class SkinStyle {
  final SkinStyleKind kind;

  const SkinStyle(this.kind);

  static const classic = SkinStyle(SkinStyleKind.classic);
  static const glossy = SkinStyle(SkinStyleKind.glossy);
  static const modern = SkinStyle(SkinStyleKind.modern);

  bool get isClassic => kind == SkinStyleKind.classic;
  bool get isGlossy => kind == SkinStyleKind.glossy;
  bool get isModern => kind == SkinStyleKind.modern;

  double get buttonRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 4,
    SkinStyleKind.modern => 7,
  };
  double get insetRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 3,
    SkinStyleKind.modern => 8,
  };
  double get screenRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 6,
    SkinStyleKind.modern => 12,
  };
  double get screenContentRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 3,
    SkinStyleKind.modern => 8,
  };
  double get insetContentRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 2,
    SkinStyleKind.modern => 6,
  };
  double get windowRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 8,
    SkinStyleKind.modern => 12,
  };
  double get titleBarRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 4,
    SkinStyleKind.modern => 10,
  };
  double get titleInnerRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 3,
    SkinStyleKind.modern => 7,
  };
  double get menuRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 3,
    SkinStyleKind.modern => 8,
  };
  double get grooveRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 2,
    SkinStyleKind.modern => 4,
  };
  double get knobRadius => switch (kind) {
    SkinStyleKind.classic => 0,
    SkinStyleKind.glossy => 3,
    SkinStyleKind.modern => 5,
  };

  Decoration raised(SkinPalette p, {bool pressed = false}) {
    if (isClassic) {
      return BevelDecoration(
        palette: p,
        surface: BevelSurface.raised,
        pressed: pressed,
      );
    }
    if (isModern) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(buttonRadius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: pressed ? p.buttonPressedGradient : p.buttonGradient,
          stops: pressed ? const [0.0, 0.5, 1.0] : const [0.0, 0.12, 0.65, 1.0],
        ),
        border: Border.all(
          color: pressed ? p.buttonPressedBorder : p.buttonBorder,
          width: 1,
        ),
        boxShadow: pressed
            ? null
            : const [
                BoxShadow(
                  color: Color(0x33000000),
                  blurRadius: 4,
                  offset: Offset(0, 2),
                ),
              ],
      );
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(buttonRadius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: pressed ? p.buttonPressedGradient : p.buttonGradient,
        stops: pressed ? const [0.0, 0.5, 1.0] : const [0.0, 0.18, 0.72, 1.0],
      ),
      border: Border.all(
        color: pressed ? p.buttonPressedBorder : p.buttonBorder,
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

  Decoration inset(SkinPalette p, {Color? color, Gradient? gradient}) {
    if (isClassic) {
      return BevelDecoration(
        palette: p,
        surface: BevelSurface.inset,
        color: color,
        gradient: gradient,
      );
    }
    if (isModern) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(insetRadius),
        color: gradient == null ? (color ?? p.insetFill) : null,
        gradient: gradient,
        border: Border.all(color: p.insetBorder, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x22000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      );
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(insetRadius),
      color: gradient == null ? (color ?? p.insetFill) : null,
      gradient: gradient,
      border: Border.all(color: p.insetBorder, width: 1),
    );
  }

  Decoration screen(SkinPalette p) {
    if (isClassic) {
      return BevelDecoration(palette: p, surface: BevelSurface.screen);
    }
    if (isModern) {
      return BoxDecoration(
        borderRadius: BorderRadius.circular(screenRadius),
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: p.screenGradient,
          stops: const [0.0, 0.55, 1.0],
        ),
        border: Border.all(color: p.screenBorder, width: 1.5),
        boxShadow: const [
          BoxShadow(
            color: Color(0x44000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      );
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(screenRadius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.screenGradient,
        stops: const [0.0, 0.55, 1.0],
      ),
      border: Border.all(color: p.screenBorder, width: 1.5),
      boxShadow: const [
        BoxShadow(
          color: Color(0x66000000),
          blurRadius: 3,
          offset: Offset(0, 1),
        ),
      ],
    );
  }

  Decoration window(SkinPalette p) {
    if (isClassic) {
      return BevelDecoration(palette: p, surface: BevelSurface.window);
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(windowRadius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.windowGradient,
        stops: const [0.0, 0.28, 0.8, 1.0],
      ),
      border: Border.all(color: p.windowEdge, width: isModern ? 1.5 : 2),
      boxShadow: [
        BoxShadow(
          color: const Color(0x99000000),
          blurRadius: isModern ? 18 : 14,
          offset: Offset(0, isModern ? 8 : 6),
        ),
      ],
    );
  }

  Decoration titleBar(SkinPalette p) {
    if (isClassic) {
      return BevelDecoration(palette: p, surface: BevelSurface.titleBar);
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(titleBarRadius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.titleGradient,
        stops: const [0.0, 0.5, 1.0],
      ),
      border: Border.all(color: p.titleBarBorder, width: 1),
      boxShadow: isModern
          ? const [
              BoxShadow(
                color: Color(0x22000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ]
          : null,
    );
  }

  Decoration titleInner(SkinPalette p) {
    if (isClassic) {
      return BevelDecoration(palette: p, surface: BevelSurface.titleInner);
    }
    return BoxDecoration(
      borderRadius: BorderRadius.circular(titleInnerRadius),
      gradient: LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: p.titleGradient,
        stops: const [0.0, 0.5, 1.0],
      ),
      border: Border.all(color: p.titleInnerBorder, width: 1),
    );
  }
}

/// Active theme tokens and surface style.
class Skin {
  Skin._();

  static SkinTheme _theme = SkinTheme.original;

  static SkinTheme get theme => _theme;
  static SkinPalette get palette => _theme.palette;
  static SkinStyle get style => _theme.style;
  static String get key => _theme.key;

  static void applyTheme(AppTheme t) {
    _theme = SkinTheme.of(t);
  }

  /// Applies any theme, including custom JSON / `.wsz` skins.
  static void applySkinTheme(SkinTheme t) {
    _theme = t;
  }

  static SkinPalette get _p => _theme.palette;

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
  static Color get spectrumBackground => _p.spectrumBackground;
  static Color get eqGrid => _p.eqGrid;
  static Color get eqGridBright => _p.eqGridBright;
  static Color get eqCurveDisabled => _p.eqCurveDisabled;
  static Color get eqCurveDot => _p.eqCurveDot;
  static Color get scrollThumb => _p.scrollThumb;
  static Color get scrollTrack => _p.scrollTrack;
  static Color get scrollBorder => _p.scrollBorder;
  static Color get selectionOverlay => _p.selectionOverlay;
  static Color get selectionText => _p.selectionText;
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
  static Color get playlistText => _p.playlistText;
  static Color get playlistCurrentText => _p.playlistCurrentText;
  static Color get playlistTextDim => _p.playlistTextDim;
  static List<Color> get appBg => _p.appBg;

  // Shape / surface helpers
  static double get buttonRadius => style.buttonRadius;
  static double get insetRadius => style.insetRadius;
  static double get screenRadius => style.screenRadius;
  static double get screenContentRadius => style.screenContentRadius;
  static double get insetContentRadius => style.insetContentRadius;
  static double get windowRadius => style.windowRadius;
  static double get menuRadius => style.menuRadius;
  static double get grooveRadius => style.grooveRadius;
  static double get knobRadius => style.knobRadius;

  static Decoration get windowDecoration => style.window(palette);
  static Decoration get titleBarDecoration => style.titleBar(palette);
  static Decoration get titleInnerDecoration => style.titleInner(palette);

  static RoundedRectangleBorder get menuShape => RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(menuRadius),
    side: BorderSide(color: menuBorder),
  );
}

/// Raised button surface for the active theme.
Decoration raisedDecoration({bool pressed = false}) =>
    Skin.style.raised(Skin.palette, pressed: pressed);

/// Sunken groove / inset field surface for the active theme.
Decoration insetDecoration({Color? color, Gradient? gradient}) =>
    Skin.style.inset(Skin.palette, color: color, gradient: gradient);

/// Display screen surface for the active theme.
Decoration screenDecoration() => Skin.style.screen(Skin.palette);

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
    shadows: buttonShadows,
  );

  /// Light lower-right highlight that gives classic button glyphs their
  /// embossed look.
  static List<Shadow>? get buttonShadows {
    if (!Skin.style.isClassic) return null;
    return [
      Shadow(
        color: Skin.panelHi.withValues(alpha: 0.95),
        offset: const Offset(0.8, 0.8),
        blurRadius: 0,
      ),
    ];
  }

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
