"""Check generated bindings, client integration, and WCAG contrast of UI roles."""
import re
from compass import launcher_files
from generate import ROOT, load_colors, load_native_colors, load_traveler_colors, load_web_colors, outputs

colors = load_colors()
native_colors = load_native_colors()
web_colors = load_web_colors()
traveler_colors = load_traveler_colors()

def luminance(hex_color):
    channels = [int(hex_color[i:i + 2], 16) / 255 for i in (1, 3, 5)]
    linear = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in channels]
    return sum(channel * weight for channel, weight in zip(linear, [0.2126, 0.7152, 0.0722]))

for path, expected in outputs(colors, web_colors, traveler_colors).items():
    assert path.read_text() == expected, f"Palette drift in {path.relative_to(ROOT)}"

for path, expected in launcher_files(ROOT, colors, web_colors, traveler_colors).items():
    assert path.read_bytes() == expected, f"Brand color drift in {path.relative_to(ROOT)}"

for project in ["web", "staff"]:
    css = (ROOT / f"apps/{project}/src/app/globals.css").read_text()
    for shared in ("theme.css", "states.css"):
        assert f"packages/design-tokens/{shared}" in css, f"{project} is missing {shared}"
assert "packages/design-tokens/traveler-theme.css" in (ROOT / "apps/web/src/app/globals.css").read_text(), "web is missing traveler-theme.css"

# The staff console shares the traveler theme: same import order as apps/web, then surface.css.
staff_css = (ROOT / "apps/staff/src/app/globals.css").read_text()
order = [staff_css.find(f"packages/design-tokens/{name}") for name in ("theme.css", "components.css", "traveler-theme.css", "surface.css")]
assert -1 not in order and order == sorted(order), "staff must import theme.css, components.css, traveler-theme.css, then surface.css"
staff_layout = (ROOT / "apps/staff/src/app/layout.tsx").read_text()
assert "design-tokens/traveler-colors.json" in staff_layout and "web-colors.json" not in staff_layout, "staff themeColor must come from traveler-colors.json"
assert "fonts/geist/" in staff_layout, "staff must load the shared Geist files"
assert not re.search(r"#[\da-fA-F]{3,8}(?![\w-])", (ROOT / "packages/design-tokens/surface.css").read_text()), "surface.css must use palette roles only"

# Mobile follows the same black-and-lemon roles; Dart field names stay those of tokens.json.
for key, value in colors.items():
    assert value.upper() == traveler_colors[key].upper(), f"tokens.json {key} must match traveler-colors.json"

def blend(foreground, background, alpha):
    mix = [round(int(foreground[i:i + 2], 16) * alpha + int(background[i:i + 2], 16) * (1 - alpha)) for i in (1, 3, 5)]
    return "#" + "".join(f"{channel:02X}" for channel in mix)
assert 'travel_palette.g.dart' in (ROOT / 'apps/mobile/lib/core/travel_theme.dart').read_text()

pairs = {
    "ink": ("paper", "surface", "muted", "tint"),
    "secondaryText": ("paper", "surface", "muted"),
    "accent": ("paper", "surface", "muted"),
    "accentText": ("accent", "accentHover"),
    "onTint": ("tint",), "onHarbor": ("harbor",), "seafoam": ("harbor",),
    "error": ("paper", "errorSurface"),
    "focus": ("paper", "surface", "muted", "tint"),
    "controlBorder": ("surface", "paper"),
}
pairs_traveler = {"success": ("paper", "successSurface"), "warning": ("paper", "warningSurface")}

# Staff-specific pairs on the traveler palette: lemon focus ring on ink panels (3:1), ink focus on the
# lemon nav pill (3:1), status pills, the validation red, and the translucent white text on ink bands.
staff_palette = {**traveler_colors,
                 "bandText": blend(traveler_colors["onHarbor"], traveler_colors["harbor"], .74),
                 "factText": blend(traveler_colors["onHarbor"], traveler_colors["harbor"], .88)}
staff_pairs = [("seafoam", "harbor", 3), ("tint", "accent", 3), ("focus", "tint", 3), ("focus", "surface", 3),
               ("onTint", "tint", 4.5), ("onHarbor", "harbor", 4.5), ("bandText", "harbor", 4.5), ("factText", "harbor", 4.5),
               ("success", "successSurface", 4.5), ("warning", "warningSurface", 4.5), ("error", "errorSurface", 4.5),
               ("error", "surface", 4.5), ("ink", "muted", 4.5), ("secondaryText", "muted", 4.5), ("controlBorder", "surface", 3)]
for foreground, background, minimum in staff_pairs:
    dark, light = sorted([luminance(staff_palette[foreground]), luminance(staff_palette[background])])
    ratio = (light + 0.05) / (dark + 0.05)
    assert ratio >= minimum, f"staff {foreground} on {background} has contrast {ratio:.2f}, minimum {minimum}"
    print(f"staff {foreground} on {background}: {ratio:.2f}:1")
for platform, palette in (("web", web_colors), ("traveler", traveler_colors), ("mobile", colors)):
    for foreground, backgrounds in {**pairs, **(pairs_traveler if platform == "traveler" else {})}.items():
        minimum = 3 if foreground in ("focus", "controlBorder") else 4.5
        for background in backgrounds:
            dark, light = sorted([luminance(palette[foreground]), luminance(palette[background])])
            ratio = (light + 0.05) / (dark + 0.05)
            assert ratio >= minimum, f"{foreground} on {background} has contrast {ratio:.2f}, minimum {minimum}"
            print(f"{platform} {foreground} on {background}: {ratio:.2f}:1")

# Native traveler app roles (tokens.json native, docs/design/mobile.md 4.1). The success and warning
# pairs are the traveler palette's own values, and the translucent roles are measured as they are
# painted: blended over the surface they sit on.
for key in ("success", "successSurface", "warning", "warningSurface"):
    assert native_colors[key].upper() == traveler_colors[key].upper(), f"tokens.json native {key} must match traveler-colors.json"

def over(value, background):
    """A #RRGGBB or #RRGGBBAA role as painted over an opaque background."""
    if len(value) == 7:
        return value
    return blend(value[:7], background, int(value[7:9], 16) / 255)

mobile_palette = {**colors, **native_colors}
mobile_palette["onInkQuietOnInk"] = over(native_colors["onInkQuiet"], colors["ink"])
mobile_palette["onInkQuietOnRaised"] = over(native_colors["onInkQuiet"], native_colors["inkRaised"])
native_pairs = [
    # Documents: text on the money stub inside a white document.
    ("ink", "stub", 4.5), ("secondaryText", "stub", 4.5), ("success", "stub", 4.5), ("warning", "stub", 4.5),
    # Tier and status tones on their surfaces and on Paper (DESIGN.md Money Signal Rule).
    ("success", "successSurface", 4.5), ("success", "paper", 4.5),
    ("warning", "warningSurface", 4.5), ("warning", "paper", 4.5), ("warning", "muted", 4.5),
    # The Ink price stub and refund tracker: white and 74% white text, the Lemon action's edge.
    ("onInk", "ink", 4.5), ("onInkQuietOnInk", "ink", 4.5), ("tint", "ink", 3),
    # A disabled Lemon action on Ink still reads (quiet text on Ink Raised).
    ("onInkQuietOnRaised", "inkRaised", 4.5),
    # Ink text and the Ink focus ring on the native grounds.
    ("ink", "muted", 4.5), ("secondaryText", "muted", 4.5), ("controlBorder", "stub", 3),
]
for foreground, background, minimum in native_pairs:
    dark, light = sorted([luminance(mobile_palette[foreground]), luminance(mobile_palette[background])])
    ratio = (light + 0.05) / (dark + 0.05)
    assert ratio >= minimum, f"mobile {foreground} on {background} has contrast {ratio:.2f}, minimum {minimum}"
    print(f"mobile {foreground} on {background}: {ratio:.2f}:1")

# A new feature should consume a role instead of introducing a local palette.
for surface, types in [("apps/web/src", {".css", ".tsx", ".ts"}),
                       ("apps/staff/src", {".css", ".tsx", ".ts"}),
                       ("apps/mobile/lib", {".dart"})]:
    for path in (ROOT / surface).rglob("*"):
        if path.suffix not in types or path.name == "travel_palette.g.dart":
            continue
        if path.suffix == ".dart":
            pattern = r"\bColor\(\s*0x[\da-fA-F]{8}\b|\b(?:CupertinoColors|Colors)\.(?!transparent\b)"
        else:
            utility = r"\b(?:bg|text|border|outline|ring|fill|stroke)-(?:white|black|(?:red|rose|pink|purple|indigo|blue|cyan|sky|teal|green|emerald|yellow|amber|orange|lime|stone|gray|slate|neutral|zinc)-\d+)\b"
            pattern = r"#[\da-fA-F]{3,8}(?![\w-])|" + utility
        assert not re.search(pattern, path.read_text()), f"Use a shared color role in {path.relative_to(ROOT)}"

# Staff source: one icon family through the local wrapper, the shared Geist face only, and lemon is
# never a text colour (it fails contrast on white).
for path in (ROOT / "apps/staff/src").rglob("*"):
    if path.suffix not in {".css", ".tsx", ".ts"} or ".test." in path.name:
        continue
    text = path.read_text()
    where = path.relative_to(ROOT)
    assert "lucide-react" not in text, f"Import icons through @/components/icons in {where}"
    if path.name != "icons.tsx":
        assert "@hugeicons/" not in text, f"Import icons through @/components/icons in {where}"
    assert not re.search(r"font-editorial|newsreader|public-sans", text, re.I), f"Staff uses Geist only: {where}"
    assert not re.search(r"(?<![\w-])color:\s*var\(--color-(?:tint|seafoam)\)|\btext-(?:tint|seafoam)\b", text), f"Lemon is not a text colour: {where}"
