#!/usr/bin/env python3
"""Icône de saison de l'application (propriétaire 23/12/2026).

Pose l'accessoire de la saison (chapeau de Noël…) et/ou la couronne de houx sur l'icône, au moment
de la compilation. L'icône est remplacée À LA MÊME PLACE par la mise à jour : pas de deuxième icône,
pas de raccourci supprimé, quel que soit l'appareil. Le logo n'est jamais modifié : il est seulement
réduit pour laisser la place au décor.

  python3 tool/season_icons.py <variante>      ex. santa_hat-wreath, party_hat, wreath, none
  python3 tool/season_icons.py --from-site     lit la saison en cours sur corabeille.com (lecture seule)

Seule bibliothèque nécessaire : Pillow (pip install pillow).
"""
import json, os, sys, urllib.request
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
A = lambda *p: os.path.join(ROOT, *p)
ACCESSORIES = {"santa_hat", "party_hat", "flag_ben", "flower"}
DARK = (25, 25, 18, 255)


def parse(variant):
    variant = (variant or "none").strip()
    frame = "wreath" if variant == "wreath" or variant.endswith("-wreath") else None
    acc = variant.replace("-wreath", "") if variant != "wreath" else None
    if acc not in ACCESSORIES:
        acc = None
    return acc, frame


def variant_of(theme):
    acc = theme.get("accessory") if theme.get("accessory") in ACCESSORIES else None
    frame = "wreath" if theme.get("frame") == "wreath" else None
    if not acc and not frame:
        return "none"
    return (acc or "") + ("-wreath" if acc and frame else ("wreath" if frame else ""))


def img(name, size):
    return Image.open(A("assets", *name.split("/"))).convert("RGBA").resize(size, Image.LANCZOS)


def compose(size, acc=None, frame=None, bg=None, content=1.0):
    c = Image.new("RGBA", (size, size), bg or (0, 0, 0, 0))
    box = int(size * content)
    o = (size - box) // 2
    if frame == "wreath":
        wsz = int(box * 0.98)
        wo = o + (box - wsz) // 2 + int(box * 0.02)
        s = int(wsz * 0.70)
        x = y = wo + (wsz - s) // 2
        c.alpha_composite(img("season/wreath.png", (wsz, wsz)), (wo, wo))
    else:
        s = int(box * (0.80 if acc else 1.0))
        x = o + (box - s) // 2
        y = o + box - s - (int(box * 0.02) if acc else 0)
    c.alpha_composite(img("brand/logo.png", (s, s)), (x, y))
    if acc:
        w = int(s * (0.48 if frame else 0.56))
        hat = img(f"season/{acc}.png", (w, int(w * 0.9))).rotate(14, expand=True, resample=Image.BICUBIC)
        lift = 0.80 if frame else 0.52
        c.alpha_composite(hat, (x + int(s * (0.0 if frame else 0.10)), max(0, y - int(hat.height * lift))))
    return c


def apply(variant):
    acc, frame = parse(variant)
    if not acc and not frame:
        print("Icône habituelle (aucune saison).")
        return
    res = A("android", "app", "src", "main", "res")
    for dpi, (leg, fg) in {"mdpi": (48, 108), "hdpi": (72, 162), "xhdpi": (96, 216), "xxhdpi": (144, 324), "xxxhdpi": (192, 432)}.items():
        compose(leg, acc, frame).save(os.path.join(res, f"mipmap-{dpi}", "ic_launcher.png"))
        compose(fg, acc, frame, DARK, 0.80).save(os.path.join(res, f"drawable-{dpi}", "ic_launcher_foreground.png"))
    compose(256, acc, frame).save(A("windows", "runner", "resources", "app_icon.ico"),
                                  sizes=[(16, 16), (24, 24), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    os.makedirs(A("build", "season"), exist_ok=True)
    compose(512, acc, frame).save(A("build", "season", "linux-icon.png"))
    print(f"Icône de saison appliquée : {variant}")


def from_site():
    req = urllib.request.Request("https://corabeille.com/api/app/v1/fn/seasonTheme", data=b"{}",
                                 headers={"content-type": "application/json", "user-agent": "CORABEILLE-app-build/1.0 (+https://corabeille.com)", "accept": "application/json"}, method="POST")
    try:
        with urllib.request.urlopen(req, timeout=20) as r:
            d = json.loads(r.read().decode())
        d = d.get("data", d)
        if not d.get("enabled") or not d.get("theme"):
            return "none"
        return variant_of(d["theme"])
    except Exception as e:  # jamais bloquant : l'icône habituelle reste
        print(f"Saison illisible ({e}) : icône habituelle.", file=sys.stderr)
        return "none"


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "--from-site"
    v = from_site() if arg == "--from-site" else arg
    if len(sys.argv) > 2 and sys.argv[2] == "--print":
        print(v)
    else:
        apply(v)
