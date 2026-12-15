"""Render the navigation compass in the app launchers and browser tabs."""
import json
import math
import struct
import zlib


def compass_png(size, colors):
    background = bytes.fromhex(colors["harbor"][1:])
    foreground = bytes.fromhex(colors["seafoam"][1:])
    radius, stroke = size * .32, size * .042
    length, width = size * .25, size * .088
    slope = math.hypot(1 / length, 1 / width)
    diagonal = math.sqrt(.5)
    raw = bytearray()
    for y in range(size):
        raw.append(0)  # PNG scanline without a filter
        for x in range(size):
            dx, dy = x + .5 - size / 2, y + .5 - size / 2
            ring = stroke / 2 - abs(math.hypot(dx, dy) - radius)
            along = abs((dx - dy) * diagonal)
            across = abs((dx + dy) * diagonal)
            needle = (1 - along / length - across / width) / slope
            coverage = min(1, max(0, .5 + max(ring, needle)))
            if coverage == 0:
                raw.extend(background)
            elif coverage == 1:
                raw.extend(foreground)
            else:
                raw.extend(round(a + (b - a) * coverage) for a, b in zip(background, foreground))

    def chunk(kind, data):
        checksum = zlib.crc32(kind + data)
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", checksum)

    header = struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")


def launcher_files(root, colors, web_colors, traveler_colors):
    ios = root / "apps/mobile/ios/Runner/Assets.xcassets/AppIcon.appiconset"
    inventory = json.loads((ios / "Contents.json").read_text())
    sizes = {}
    for entry in inventory["images"]:
        points = float(entry["size"].split("x")[0])
        sizes[ios / entry["filename"]] = round(points * float(entry["scale"].rstrip("x")))
    android = root / "apps/mobile/android/app/src/main/res"
    for density, size in {"mdpi":48, "hdpi":72, "xhdpi":96, "xxhdpi":144, "xxxhdpi":192}.items():
        sizes[android / f"mipmap-{density}/ic_launcher.png"] = size
    images = {size: compass_png(size, colors) for size in set(sizes.values())}
    files = {path: images[size] for path, size in sizes.items()}
    files[root / "apps/web/src/app/icon.svg"] = (root / "packages/design-tokens/flight-path.svg").read_bytes()
    # Staff tab icon: the compass on an ink tile with a lemon needle, distinct from the traveler flight path.
    files[root / "apps/staff/src/app/icon.png"] = compass_png(64, traveler_colors)
    return files
