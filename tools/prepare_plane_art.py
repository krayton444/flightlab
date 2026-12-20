#!/usr/bin/env python3
"""Turn the glider sprite parts into the app's plane art.

    python3 -I tools/prepare_plane_art.py PARTS_DIR

PARTS_DIR holds the cropped part PNGs from the sprite sheet (fuselage-long.png,
wing-medium.png, tail-small.png, ...). For each part this:

  * crops it to its opaque pixels plus a small margin,
  * splits each tail into its fin and its stabiliser, so the stabiliser can
    turn with the elevator while the fin stays put,
  * scales it down to about `DENSITY` pixels per metre of the size the game
    draws it at (never up), which is sharp at the closest replay zoom on an
    iPad at 2x and an iPhone at 3x,
  * writes it into App/Assets.xcassets/Plane, and
  * measures the points the game places it by (leading and trailing edges,
    hub centre, the opaque box) into App/PlaneArtGeometry.swift.

Run it again after a redo of the art; nothing else needs to change unless a
part's shape changes a lot.
"""
import json
import os
import sys

from PIL import Image

DENSITY = 900          # pixels per metre at the game's drawn size
SHEET = 1000           # pixels per metre the artist drew at (the long
                       # fuselage's 1,000 px is its 1.0 m panel)
MARGIN = 2             # transparent pixels kept round each part
ALPHA = 40             # alpha at or above which a pixel counts as the part

# Roughly the metres each part spans on screen (its width, unless noted):
# only a target for the downscale, so it lands near DENSITY. The game sizes
# the parts itself, in PlaneArt.swift: wings and stabilisers to their
# chords, the hull to its span, everything else from metresPerPixel.
DRAWN_WIDTH = {
    "fuselage-long": 1.14, "fuselage-short": 0.87,
    "wing-small": 0.18, "wing-medium": 0.24, "wing-large": 0.30,
    "tail-small": 0.12, "tail-large": 0.14,           # stabiliser chord
    "propeller": 0.05, "propeller-spin": 0.06,
    "nose-weight": 0.065, "canopy-pilot": 0.16,
    "crash-nose": 0.20, "crash-panel": 0.28, "crash-wing": 0.24, "crash-tail": 0.17,
}

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
ASSETS = os.path.join(ROOT, "App", "Assets.xcassets")
GEOMETRY = os.path.join(ROOT, "App", "PlaneArtGeometry.swift")


def pad(im):
    """The part on a canvas with MARGIN clear pixels all round, so a crop
    always has room for its margin and edges never touch the border."""
    out = Image.new("RGBA", (im.width + 2 * MARGIN, im.height + 2 * MARGIN), (0, 0, 0, 0))
    out.paste(im, (MARGIN, MARGIN))
    return out


def opaque(im):
    return im.getchannel("A").point(lambda v: 255 if v >= ALPHA else 0)


def crop(im, box=None):
    box = box or opaque(im).getbbox()
    x0, y0, x1, y1 = box
    return im.crop((max(0, x0 - MARGIN), max(0, y0 - MARGIN),
                    min(im.width, x1 + MARGIN), min(im.height, y1 + MARGIN)))


def column_mid(mask, x):
    px = mask.load()
    ys = [y for y in range(mask.height) if px[x, y]]
    return (min(ys) + max(ys)) / 2


def edges(im):
    """Leading edge (rightmost opaque column) and trailing edge (leftmost),
    each at the middle of its opaque run, in pixels, origin bottom-left."""
    m = opaque(im)
    x0, _, x1, _ = m.getbbox()
    le = (x1 - 0.5, im.height - column_mid(m, x1 - 1))
    te = (x0 + 0.5, im.height - column_mid(m, x0))
    return le, te


def split_tail(im):
    """Fin above the stabiliser's top, stabiliser below. The fin keeps a
    few rows of overlap so no seam opens where they meet."""
    m = opaque(im)
    px = m.load()
    w, h = im.size
    x0, y0, x1, y1 = m.getbbox()
    # Only the stabiliser reaches the front quarter of the tail; its top
    # there is where the fin ends.
    stab_top = min(y for x in range(x0 + int(0.75 * (x1 - x0)), x1)
                   for y in range(h) if px[x, y])
    fin = im.crop((0, 0, w, stab_top + 3))
    # Keep only the fin's own columns in the fin.
    fm = opaque(fin).load()
    fin_cols = [x for x in range(w) if any(fm[x, y] for y in range(stab_top - 2))]
    fin = fin.crop((0, 0, max(fin_cols) + 3, fin.height))
    stab = im.crop((0, stab_top, w, h))
    return fin, stab, stab_top


def resize(im, scale):
    if scale >= 1:
        return im, 1.0
    size = (max(1, round(im.width * scale)), max(1, round(im.height * scale)))
    return im.resize(size, Image.LANCZOS), size[0] / im.width


def write(name, im):
    folder = os.path.join(ASSETS, "Plane", f"{name}.imageset")
    os.makedirs(folder, exist_ok=True)
    im.save(os.path.join(folder, f"{name}.png"), optimize=True)
    with open(os.path.join(folder, "Contents.json"), "w") as f:
        json.dump({"images": [{"filename": f"{name}.png", "idiom": "universal"}],
                   "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")


def box(im):
    """Opaque box, pixels, origin bottom-left: (minX, minY, maxX, maxY)."""
    x0, y0, x1, y1 = opaque(im).getbbox()
    return (x0, im.height - y1, x1, im.height - y0)


def swift_entry(name, im, scale, **points):
    """`scale`: how much the part was shrunk from the artist's pixels."""
    b = box(im)
    fields = [f"size: CGSize(width: {im.width}, height: {im.height})",
              f"opaque: CGRect(x: {b[0]}, y: {b[1]}, width: {b[2] - b[0]}, height: {b[3] - b[1]})",
              f"metresPerPixel: {1 / (SHEET * scale):.7f}"]
    for key, (x, y) in points.items():
        fields.append(f"{key}: CGPoint(x: {x:.2f}, y: {y:.2f})")
    return f'        "{name}": .init({", ".join(fields)}),'


def main(parts):
    os.makedirs(os.path.join(ASSETS, "Plane"), exist_ok=True)
    for path, body in [(os.path.join(ASSETS, "Contents.json"), {"info": {"author": "xcode", "version": 1}}),
                       (os.path.join(ASSETS, "Plane", "Contents.json"),
                        {"info": {"author": "xcode", "version": 1},
                         "properties": {"provides-namespace": False}})]:
        with open(path, "w") as f:
            json.dump(body, f, indent=2)
            f.write("\n")

    entries = []
    for name, metres in DRAWN_WIDTH.items():
        im = crop(pad(Image.open(os.path.join(parts, f"{name}.png")).convert("RGBA")))
        if name.startswith("tail-"):
            fin, stab, stab_top = split_tail(im)
            stab_box = opaque(stab).getbbox()
            stab = crop(stab)
            # Where the stabiliser's crop sits in the tail's pixels.
            off_x = max(0, stab_box[0] - MARGIN)
            off_y = stab_top + max(0, stab_box[1] - MARGIN)
            le, te = edges(stab)
            # The stabiliser's trailing edge, in the fin's pixels (origin
            # bottom-left): the fin is placed by it.
            te_in_fin = (te[0] + off_x, fin.height - (off_y + stab.height - te[1]))
            scale = DENSITY * metres / (le[0] - te[0])
            stab, k = resize(stab, scale)
            # Same scale for the fin, so its root still matches the
            # stabiliser it stood on.
            fin, kf = resize(fin, k)
            le, te = edges(stab)
            write(f"{name}-stab", stab)
            write(f"{name}-fin", fin)
            entries.append(swift_entry(f"{name}-stab", stab, k, leadingEdge=le, trailingEdge=te))
            # `root`: the bottom of the fin, straight above the stabiliser's
            # trailing edge. `trailingEdge`: that trailing edge itself.
            entries.append(swift_entry(f"{name}-fin", fin, kf,
                                       trailingEdge=(te_in_fin[0] * kf, te_in_fin[1] * kf),
                                       root=(te_in_fin[0] * kf, 3 * kf)))
            continue
        im, k = resize(im, DENSITY * metres / (box(im)[2] - box(im)[0]))
        write(name, im)
        if name.startswith("wing-"):
            le, te = edges(im)
            entries.append(swift_entry(name, im, k, leadingEdge=le, trailingEdge=te))
        else:
            entries.append(swift_entry(name, im, k))

    with open(GEOMETRY, "w") as f:
        f.write("// Generated by tools/prepare_plane_art.py. Do not edit by hand.\n\n")
        f.write("import CoreGraphics\n\n")
        f.write("/// Measurements of the plane sprites, in their own pixels, origin\n")
        f.write("/// bottom-left. `opaque` is the box round the part itself.\n")
        f.write("enum PlaneArtGeometry {\n")
        f.write("    struct Sprite: Sendable {\n")
        f.write("        var size: CGSize\n        var opaque: CGRect\n")
        f.write("        /// Metres per pixel at the scale the artist drew the parts.\n")
        f.write("        var metresPerPixel: Double\n")
        f.write("        var leadingEdge: CGPoint = .zero\n        var trailingEdge: CGPoint = .zero\n")
        f.write("        var root: CGPoint = .zero\n    }\n\n")
        f.write("    static let sprites: [String: Sprite] = [\n")
        f.write("\n".join(entries) + "\n    ]\n}\n")


if __name__ == "__main__":
    main(sys.argv[1])
