"""Generate the shared Tailwind and Flutter palette from tokens.json."""
import argparse
import json
import re
from pathlib import Path

from compass import launcher_files

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
CSS_NAMES = {
    "ink": "foreground", "paper": "background", "surface": "surface",
    "secondaryText": "secondary", "border": "line", "controlBorder": "control-line",
    "muted": "muted", "accent": "accent", "accentText": "accent-foreground",
    "accentHover": "accent-hover", "tint": "tint", "onTint": "on-tint",
    "harbor": "harbor", "onHarbor": "on-harbor", "seafoam": "seafoam",
    "focus": "focus", "error": "danger", "errorSurface": "danger-surface",
    "errorBorder": "danger-line",
}

def load_colors():
    tokens = json.loads((HERE / "tokens.json").read_text())
    colors = {k: v for k, v in tokens.items() if k not in ("space", "motionMs", "native")}
    if colors.keys() != CSS_NAMES.keys() or not all(
        isinstance(v, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}", v) for v in colors.values()
    ):
        raise ValueError("Every named palette role needs one six-digit hex value and one CSS mapping.")
    return colors

# Native-only roles for the Flutter app (docs/design/mobile.md 4.1, DESIGN.md "Native traveler app"):
# the money stub, text and rules on the Ink price stub, the disabled Lemon action on Ink, the success
# and warning pairs, and the photo outline. They are written to travel_palette.g.dart only, so every
# web and staff output stays byte-identical. Values are #RRGGBB or #RRGGBBAA (CSS order, alpha last).
NATIVE_ROLES = ("stub", "onInk", "onInkQuiet", "onInkRule", "inkRaised", "success", "successSurface",
                "warning", "warningSurface", "photoOutline",
                "clearMint", "cardShadow", "contourLine", "sheetShadow", "planningShadow",
                "overlaySoft", "modalScrim", "mintVeil", "glassSurface", "photoScrim",
                "travelGreen", "headline", "labelStrong", "navy", "mediaPlaceholder",
                "profileBlue", "fieldLabel", "planningDetail", "planningChevron", "profileQuiet",
                "skyMiddle", "sky", "horizon", "fieldDivider", "tabDivider",
                "skyPale", "mintBorder", "rule", "mintRule", "favorite",
                "gold", "softRule", "goldLight", "mint", "mintSurface",
                "quietSurface", "favoriteSpark", "favoriteHalo", "planningHighlight", "selectedCategory",
                "travelYellow", "favoriteSurface", "lemonLight", "black", "shadowLight",
                "shadowDark", "cardPulse",
                "tripPhotoTop", "tripPhotoMiddle", "tripPhotoBase",
                "tripShortcutStart", "tripShortcutMiddle", "tripShortcutEnd",
)

def load_native_colors():
    tokens = json.loads((HERE / "tokens.json").read_text())
    native = tokens.get("native", {})
    if tuple(native.keys()) != NATIVE_ROLES or not all(
        isinstance(v, str) and re.fullmatch(r"#[0-9A-Fa-f]{6}(?:[0-9A-Fa-f]{2})?", v) for v in native.values()
    ):
        raise ValueError("tokens.json native needs exactly the native roles, each #RRGGBB or #RRGGBBAA.")
    return native

def dart_color(value):
    """#RRGGBB or #RRGGBBAA as a Dart Color literal (0xAARRGGBB)."""
    rgb, alpha = value[1:7].lower(), (value[7:9] or "ff").lower()
    return f"Color(0x{alpha}{rgb})"

# Keep the established web utility names compatible with previously shipped components.
WEB_ROLES = {"inverse": "harbor", "onInverse": "onHarbor", "inverseAccent": "seafoam"}

def load_web_colors():
    tokens = json.loads((HERE / "web-colors.json").read_text())
    colors = {WEB_ROLES.get(k, k): v for k,v in tokens.items()}
    if colors.keys() != CSS_NAMES.keys() or not all(re.fullmatch(r"#[0-9A-Fa-f]{6}", value) for value in colors.values()):
        raise ValueError("Each web palette role needs one named six-digit color.")
    return colors

# traveler-colors.json is the black-and-lemon palette for both web apps: apps/web and apps/staff load
# traveler-theme.css after theme.css (web-colors.json), which stays the shared base layer.
TRAVELER_EXTRA = {"success": "success", "successSurface": "success-surface",
                  "warning": "warning", "warningSurface": "warning-surface"}

def load_traveler_colors():
    tokens = json.loads((HERE / "traveler-colors.json").read_text())
    colors = {WEB_ROLES.get(k, k): v for k, v in tokens.items()}
    if colors.keys() != CSS_NAMES.keys() | TRAVELER_EXTRA.keys() or not all(
        re.fullmatch(r"#[0-9A-Fa-f]{6}", value) for value in colors.values()
    ):
        raise ValueError("Each traveler palette role needs one named six-digit color.")
    return colors

def traveler_css(traveler_colors):
    css = ["/* Generated from traveler-colors.json by generate.py. Loaded after theme.css by apps/web and apps/staff. */",
           "@theme static {"]
    for key, name in {**CSS_NAMES, **TRAVELER_EXTRA}.items():
        css.append(f"  --color-{name}: {traveler_colors[key]};")
    return "\n".join(css + ["}", ""])

def outputs(colors, web_colors, traveler_colors, native_colors=None):
    native_colors = load_native_colors() if native_colors is None else native_colors
    css = ["/* Generated from web-colors.json by generate.py. */", "@theme static {"]
    dart = ["// Generated from packages/design-tokens/tokens.json. Do not edit by hand.",
            "import 'dart:ui';", "", "abstract final class TravelPalette {"]
    for key, name in CSS_NAMES.items():
        css.append(f"  --color-{name}: {web_colors[key]};")
        dart.append(f"  static const {key} = Color(0xff{colors[key][1:].lower()});")
    dart += ["", "  // Native traveler app roles (tokens.json native)."]
    for key, value in native_colors.items():
        dart.append(f"  static const {key} = {dart_color(value)};")
    # The native splash is Ink (docs/design/mobile.md 6.1): Android reads travel_splash, the iOS launch
    # storyboard is painted Ink; the Flutter host view (Main) stays Paper under the first frame.
    android_colors = """<?xml version="1.0" encoding="utf-8"?>
<resources>
    <!-- Generated from packages/design-tokens/tokens.json. -->
    <color name="travel_paper">{paper}</color>
    <color name="travel_accent">{accent}</color>
    <color name="travel_splash">{ink}</color>
</resources>
""".format(**colors)
    def storyboard_color(hex_color):
        channels = [int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
        rgb = " ".join(f'{k}="{v:.10f}"' for k, v in zip(("red", "green", "blue"), channels))
        return f'<color key="backgroundColor" {rgb} alpha="1" colorSpace="custom" customColorSpace="sRGB"/>'
    storyboards = {}
    for name, role in (("LaunchScreen", "ink"), ("Main", "paper")):
        path = ROOT / f"apps/mobile/ios/Runner/Base.lproj/{name}.storyboard"
        source, count = re.subn(r'<color key="backgroundColor"[^>]*/>', storyboard_color(colors[role]), path.read_text())
        if count != 1:
            raise ValueError(f"Expected one background color in {path.name}.")
        storyboards[path] = source
    return {
        **storyboards,
        ROOT / "apps/mobile/android/app/src/main/res/values/colors.xml": android_colors,
        HERE / "theme.css": "\n".join(css + ["}", ""]),
        HERE / "traveler-theme.css": traveler_css(traveler_colors),
        ROOT / "apps/mobile/lib/core/travel_palette.g.dart": "\n".join(dart + ["}", ""]),
    }

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true")
    args = parser.parse_args()
    colors = load_colors()
    web_colors = load_web_colors()
    traveler_colors = load_traveler_colors()
    files = {path: text.encode() for path, text in outputs(colors, web_colors, traveler_colors).items()}
    files.update(launcher_files(ROOT, colors, web_colors, traveler_colors))
    for target, source in files.items():
        if args.check:
            if not target.exists() or target.read_bytes() != source:
                raise SystemExit(f"Palette drift in {target.relative_to(ROOT)}. Run {Path(__file__).relative_to(ROOT)}.")
        else:
            if not target.exists() or target.read_bytes() != source:
                target.write_bytes(source)
