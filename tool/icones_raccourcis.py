#!/usr/bin/env python3
"""Icônes des raccourcis (appui long sur l'icône de l'application), 09/12/2026.

Propriétaire : « les icônes des raccourcis ne sont pas là ». Android affichait le robot par
défaut (aucune icône donnée) et l'abeille blanche sur fond blanc pour « Urgence abeilles ».
Une seule source produit :
  - Android : android/app/src/main/res/drawable/ic_sc_<nom>.xml (vectoriel, tous les écrans) ;
  - iPhone : ios/Runner/Assets.xcassets/ic_sc_<nom>.imageset (PNG 1x, 2x, 3x) ;
  - un aperçu PNG pour vérifier le rendu (tool/apercu_raccourcis.png).
Couleurs de la charte : Or Miel #D4AF37 et noir ; rouge pour l'urgence.
Lancement : python3 tool/icones_raccourcis.py (nécessite rsvg-convert).
"""
import json
import os
import subprocess
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GOLD, INK, RED, WHITE = "#D4AF37", "#1A1A1A", "#C62828", "#FFFFFF"

# Glyphes (Material Icons, viewport 24) ; l'abeille reprend ic_stat_bee.
BEE = [
    {"rot": (-25, 9, 8), "d": "M9,4.2a2.6,3.8 0 1,0 0.01,0z", "alpha": 0.85},
    {"rot": (25, 15, 8), "d": "M15,4.2a2.6,3.8 0 1,0 0.01,0z", "alpha": 0.85},
    {"d": "M12,4.6m-2,0a2,2 0 1,0 4,0a2,2 0 1,0 -4,0"},
    {"stroke": 0.9, "d": "M11.2,3.1 Q10.4,1.4 9.2,1.6 M12.8,3.1 Q13.6,1.4 14.8,1.6"},
    {"evenodd": True, "d": "M12,6.8 C14.9,6.8 15.6,10 15.6,13.4 C15.6,17.4 13.6,20.6 12,21.6 C10.4,20.6 8.4,17.4 8.4,13.4 C8.4,10 9.1,6.8 12,6.8 Z M8.2,11.2 L15.8,11.2 L15.8,12.4 L8.2,12.4 Z M8.3,14.6 L15.7,14.6 L15.7,15.8 L8.3,15.8 Z M9,18 L15,18 L15,19 L9,19 Z"},
]
ICONS = {
    "urgence": (RED, WHITE, BEE),
    "scanner": (GOLD, INK, [{"d": "M9.5,6.5v3h-3v-3H9.5 M11,5H5v6h6V5L11,5z M9.5,14.5v3h-3v-3H9.5 M11,13H5v6h6V13L11,13z M17.5,6.5v3h-3v-3H17.5 M19,5h-6v6h6V5L19,5z M13,13h1.5v1.5H13V13z M14.5,14.5H16V16h-1.5V14.5z M16,13h1.5v1.5H16V13z M13,16h1.5v1.5H13V16z M14.5,17.5H16V19h-1.5V17.5z M16,16h1.5v1.5H16V16z M17.5,14.5H19V16h-1.5V14.5z M17.5,17.5H19V19h-1.5V17.5z M22,7h-2V4h-3V2h5V7z M22,22v-5h-2v3h-3v2H22z M2,22h5v-2H4v-3H2V22z M2,2v5h2V4h3V2H2z"}]),
    "boutique": (GOLD, INK, [{"d": "M18,6h-2c0,-2.21 -1.79,-4 -4,-4S8,3.79 8,6H6c-1.1,0 -2,0.9 -2,2v12c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V8c0,-1.1 -0.9,-2 -2,-2zM12,4c1.1,0 2,0.9 2,2h-4c0,-1.1 0.9,-2 2,-2zM18,20H6V8h2v2c0,0.55 0.45,1 1,1s1,-0.45 1,-1V8h4v2c0,0.55 0.45,1 1,1s1,-0.45 1,-1V8h2v12z"}]),
    "voix": (GOLD, INK, [{"d": "M12,14c1.66,0 2.99,-1.34 2.99,-3L15,5c0,-1.66 -1.34,-3 -3,-3S9,3.34 9,5v6c0,1.66 1.34,3 3,3zM17.3,11c0,3 -2.54,5.1 -5.3,5.1S6.7,14 6.7,11L5,11c0,3.41 2.72,6.23 6,6.72L11,21h2v-3.28c3.28,-0.48 6,-3.3 6,-6.72h-1.7z"}]),
    "panier": (GOLD, INK, [{"d": "M7,18c-1.1,0 -1.99,0.9 -1.99,2S5.9,22 7,22s2,-0.9 2,-2 -0.9,-2 -2,-2zM1,2v2h2l3.6,7.59 -1.35,2.45c-0.16,0.28 -0.25,0.61 -0.25,0.96 0,1.1 0.9,2 2,2h12v-2L7.42,15c-0.14,0 -0.25,-0.11 -0.25,-0.25l0.03,-0.12 0.9,-1.63h7.45c0.75,0 1.41,-0.41 1.75,-1.03l3.58,-6.49c0.08,-0.14 0.12,-0.31 0.12,-0.48 0,-0.55 -0.45,-1 -1,-1H5.21l-0.94,-2H1zM17,18c-1.1,0 -1.99,0.9 -1.99,2s0.89,2 1.99,2 2,-0.9 2,-2 -0.9,-2 -2,-2z"}]),
    "commandes": (GOLD, INK, [{"d": "M3,13h2v-2H3v2zM3,17h2v-2H3v2zM3,9h2V7H3v2zM7,13h14v-2H7v2zM7,17h14v-2H7v2zM7,7v2h14V7H7z"}]),
}

# Le glyphe (24) occupe 26 sur une pastille de 48 : marge pour les lanceurs qui découpent.
SCALE, OFFSET = 26 / 24, (48 - 26) / 2


def android(bg, fg, parts):
    out = [
        '<?xml version="1.0" encoding="utf-8"?>',
        "<!-- Produit par tool/icones_raccourcis.py : ne pas modifier à la main. -->",
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"',
        '    android:width="48dp" android:height="48dp"',
        '    android:viewportWidth="48" android:viewportHeight="48">',
        f'    <path android:fillColor="{bg}" android:pathData="M24,0a24,24 0 1,0 0.01,0z" />',
        f'    <group android:translateX="{OFFSET}" android:translateY="{OFFSET}" android:scaleX="{SCALE:.4f}" android:scaleY="{SCALE:.4f}">',
    ]
    for p in parts:
        if "stroke" in p:
            el = f'<path android:strokeColor="{fg}" android:strokeWidth="{p["stroke"]}" android:strokeLineCap="round" android:pathData="{p["d"]}" />'
        else:
            extra = ' android:fillType="evenOdd"' if p.get("evenodd") else ""
            alpha = f' android:fillAlpha="{p["alpha"]}"' if "alpha" in p else ""
            el = f'<path android:fillColor="{fg}"{alpha}{extra} android:pathData="{p["d"]}" />'
        if "rot" in p:
            r, x, y = p["rot"]
            el = f'<group android:pivotX="{x}" android:pivotY="{y}" android:rotation="{r}">{el}</group>'
        out.append("        " + el)
    out += ["    </group>", "</vector>", ""]
    return "\n".join(out)


def svg(bg, fg, parts):
    body = []
    for p in parts:
        if "stroke" in p:
            el = f'<path d="{p["d"]}" fill="none" stroke="{fg}" stroke-width="{p["stroke"]}" stroke-linecap="round"/>'
        else:
            rule = ' fill-rule="evenodd"' if p.get("evenodd") else ""
            op = f' fill-opacity="{p["alpha"]}"' if "alpha" in p else ""
            el = f'<path d="{p["d"]}" fill="{fg}"{op}{rule}/>'
        if "rot" in p:
            r, x, y = p["rot"]
            el = f'<g transform="rotate({r} {x} {y})">{el}</g>'
        body.append(el)
    return (
        '<svg xmlns="http://www.w3.org/2000/svg" width="48" height="48" viewBox="0 0 48 48">'
        f'<circle cx="24" cy="24" r="24" fill="{bg}"/>'
        f'<g transform="translate({OFFSET} {OFFSET}) scale({SCALE})">{"".join(body)}</g></svg>'
    )


def render(svg_text, path, size):
    subprocess.run(
        ["rsvg-convert", "-w", str(size), "-h", str(size), "-o", path],
        input=svg_text.encode(), check=True,
    )


def main():
    res = os.path.join(ROOT, "android/app/src/main/res/drawable")
    assets = os.path.join(ROOT, "ios/Runner/Assets.xcassets")
    tmp = []
    for name, (bg, fg, parts) in ICONS.items():
        with open(os.path.join(res, f"ic_sc_{name}.xml"), "w") as f:
            f.write(android(bg, fg, parts))
        s = svg(bg, fg, parts)
        iset = os.path.join(assets, f"ic_sc_{name}.imageset")
        os.makedirs(iset, exist_ok=True)
        images = []
        for scale in (1, 2, 3):
            fn = f"ic_sc_{name}@{scale}x.png" if scale > 1 else f"ic_sc_{name}.png"
            render(s, os.path.join(iset, fn), 35 * scale)
            images.append({"idiom": "universal", "filename": fn, "scale": f"{scale}x"})
        with open(os.path.join(iset, "Contents.json"), "w") as f:
            json.dump({"images": images, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        p = f"/tmp/apercu_{name}.png"
        render(s, p, 144)
        tmp.append(p)
    if len(sys.argv) > 1:
        subprocess.run(["convert", *tmp, "+append", sys.argv[1]], check=False)


if __name__ == "__main__":
    main()
