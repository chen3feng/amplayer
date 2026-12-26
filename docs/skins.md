# Skins and colour themes

amplayer ships three built-in themes (**Original**, **Bento**, **Modern**) and
supports two lighter-weight custom skin formats that recolour the vector UI
without bitmap skinning:

1. **JSON skins** bundled in `assets/skins/*.json` (palettes or token overrides
   on a built-in base).
2. **Classic `.wsz` skins** opened by the user from **W → Open skin (.wsz)...**;
   only `pledit.txt` and `viscolor.txt` are read.

Both kinds appear alongside the built-in themes in the **W → Theme** menu and
are included in the **Alt+S** theme cycle. The selected theme/skin is persisted
between launches.

## JSON skin schema

Each file under `assets/skins/` is a UTF-8 JSON object. Unknown top-level keys
and unknown token names are rejected so typos are caught early; invalid bundled
files are skipped (with a debug log) so one bad file cannot break startup.

```json
{
  "$schema": "docs/skins.md",
  "schemaVersion": 1,
  "id": "ember",
  "label": "Ember",
  "description": "Warm amber palette layered over the Original classic skin.",
  "author": "amplayer",
  "base": "original",
  "style": "classic",
  "tokens": {
    "accent": "#FF9A3C",
    "green": "#FFB347",
    "spectrumColors": ["#B34700", "#FF7A00", "#FF9A3C", "#FFC27A", "#FFE0B0"],
    "playlistBg": ["#140D08", "#060302"]
  }
}
```

### Top-level fields

| Field | Required | Description |
| --- | --- | --- |
| `schemaVersion` | no | Must be `1` when present. |
| `id` | yes | Unique skin id matching `^[a-z0-9][a-z0-9_-]{0,63}$`. May not be `original`, `bento` or `modern` (reserved for built-ins). The theme key becomes `json:<id>`. |
| `label` | yes | Non-empty display name shown in the Theme menu. |
| `description`, `author` | no | Free-form metadata strings (currently informational). |
| `base` | no | Built-in theme whose palette is used as the starting point: `original` (default), `bento` or `modern`. |
| `style` | no | Surface style: `classic` (hard bevels, default for `original`), `glossy` (default for `bento`) or `modern` (default for `modern`). |
| `tokens` | no | Object mapping palette token names to colour values. Omitted tokens keep the base theme's values. |
| `$schema` | no | Optional documentation pointer; ignored by the loader. |

A skin with every token listed in `tokens` is a complete `SkinPalette`; a skin
with only a few tokens is an override on `base`.

### Colour values

Single-colour tokens accept `#RRGGBB`, `RRGGBB`, `#AARRGGBB` or `AARRGGBB`
(hex, case-insensitive; alpha first for 8-digit values). List tokens must be
arrays of colour strings with the exact length listed below.

### Single-colour tokens

`windowEdge`, `panelHi`, `panelLo`, `bevelDark`, `textDark`, `textLight`,
`textDim`, `onButton`, `screenTop`, `screenMid`, `screenBottom`, `green`,
`greenGlow`, `greenDim`, `teal`, `gold`, `goldBright`, `goldDark`, `yellow`,
`red`, `orange`, `orangeDeep`, `accent`, `accentBright`, `blueHi`, `blue`,
`blueLo`, `titleBarBorder`, `titleInnerBorder`, `titleRule`, `titleRuleBright`,
`ledBorderOn`, `ledBorderOff`, `menuBg`, `menuBorder`, `insetFill`,
`insetBorder`, `screenBorder`, `buttonBorder`, `buttonPressedBorder`,
`sliderGrooveBorder`, `sliderHighlight`, `knobBorder`, `knobGrip`,
`knobGripHighlight`, `volumeGroove`, `volumeGrooveBorder`, `spectrumPeak`,
`spectrumBaseline`, `spectrumReflection`, `spectrumBackground` (transparent by
default; painted behind the spectrum bars), `eqGrid`, `eqGridBright`,
`eqCurveDisabled`, `eqCurveDot`, `scrollThumb`, `scrollTrack`, `scrollBorder`,
`selectionOverlay`, `selectionText`, `hintColor`, `displayColor`, `displayDim`,
`playlistText`, `playlistCurrentText`, `playlistTextDim`.

### List tokens (gradient / multi-stop colours)

| Token | Colours |
| --- | --- |
| `buttonGradient` | 4 |
| `buttonPressedGradient` | 3 |
| `windowGradient` | 4 |
| `titleGradient` | 3 |
| `screenGradient` | 3 |
| `seekGroove` | 3 |
| `sliderGroove` | 4 |
| `knobGradient` | 3 |
| `mutedFill` | 2 |
| `seekFill` | 3 |
| `seekFillDisabled` | 2 |
| `spectrumColors` | 5 (bottom/cool → top/hot) |
| `eqGraphBg` | 2 |
| `playlistBg` | 2 |
| `playlistCurrent` | 2 |
| `playlistCurrentBorder` | 2 |
| `playlistSelected` | 2 |
| `playlistSelectedBorder` | 2 |
| `appBg` | 3 |

`SkinPalette.toTokenMap()` in `lib/skin.dart` is the authoritative list of token
names, and the parser (`lib/skin_loader.dart`) validates against it.

### Bundled skins

Any `.json` file in `assets/skins/` is discovered through the Flutter asset
manifest and loaded at startup. `assets/skins/ember.json` is the reference
example. Add a file to that directory (and re-run `flutter pub get` if needed)
to ship another skin. Do not copy third-party Winamp artwork or trademarks into
the repository.

## Classic `.wsz` skins (first step)

**W → Open skin (.wsz)...** opens a file picker. The chosen zip archive is read
in memory; bitmaps (`main.bmp`, `cbuttons.bmp`, …) are ignored and only these
text files are used (matched case-insensitively by file name, at any depth):

- `pledit.txt` — `[Text]` section:
  - `Normal` → playlist text colour (`playlistText`)
  - `Current` → current-track text colour (`playlistCurrentText`)
  - `NormalBG` → playlist background gradient (`playlistBg`)
  - `SelectedBG` → selected/current row backgrounds and borders
    (`playlistSelected*`, `playlistCurrent*`)
  - Derived tokens (`playlistTextDim`) are blended from the above.
- `viscolor.txt` — up to 24 `R,G,B` lines (classic Winamp layout):
  - line 0 → `spectrumBackground`
  - line 1 → `spectrumBaseline` and `spectrumReflection`
  - lines 2..17 → spectrum bar gradient, sampled at 17, 14, 11, 8 and 5
    (bottom/cool → top/hot)
  - lines 18..22 are oscilloscope colours and are currently ignored
  - line 23 → `spectrumPeak`

The resulting theme uses the classic **Original** surface style with only those
tokens overridden, so everything else stays consistent with the vector skin.
Malformed zips, corrupt entries, archives with neither file, or files with no
usable colours produce a **SKIN ERROR** dialog rather than crashing. The `.wsz`
path is persisted (`wszSkinPath`) and restored on the next launch; if the file
was moved or corrupted, amplayer falls back to the last built-in theme.

No Winamp assets are bundled or redistributed; `.wsz` files are read from the
user's own machine.

### Limitations

- Bitmap skinning is not supported yet.
- `pledit.txt` fonts (`[Fonts]`) are ignored; the app's Barlow Semi Condensed
  font is kept.
- `viscolor.txt` oscilloscope colours are not used by the bar visualizer.
- On platforms where the file picker only provides a temporary/cache path, a
  restored `.wsz` path may no longer exist after the OS clears its cache; the
  app then falls back to the built-in theme.
