#!/usr/bin/env python3
"""The menu bar (tray) icons: Dialtone's receiver (TrayGlyph, from make-glyphs.py) with the
presence in the corner. Writes assets/extra/Tray-<status>.png (22 px) and @2x. TraySkype-<status>:
the same from the logo in the user's copy of Skype, for "Use Skype's name and icon"."""
from pathlib import Path
from PIL import Image, ImageChops

root = Path(__file__).resolve().parent.parent
out = root / "assets/extra"

presence = {"online": "PresenceOnline", "idle": "PresenceAway", "dnd": "PresenceDoNotDisturb",
            "invisible": "PresenceOffline", "offline": "PresenceOffline", "plain": None}

# the logo dark, the S in it (white) clear
logo = Image.open(root / "assets/icons/SkypeBlue_512x512.png").convert("RGBA")
red, green, blue, alpha = logo.split()
white = ImageChops.darker(ImageChops.darker(red, green), blue).point(lambda v: int(255 * (1 - v / 255) ** 1.5))
skype = Image.new("RGBA", logo.size, (30, 30, 30, 0))
skype.putalpha(ImageChops.multiply(alpha, white))


def body(name, scale, suffix):
    if name == "TraySkype":
        return skype.resize((18 * scale, 18 * scale), Image.LANCZOS)
    return Image.open(out / f"TrayGlyph{suffix}.png").convert("RGBA")


for name, status, image in [(name, *each) for name in ("Tray", "TraySkype") for each in presence.items()]:
    for scale, suffix in [(1, ""), (2, "@2x")]:
        size = 22 * scale
        icon = Image.new("RGBA", (size, size))
        icon.alpha_composite(body(name, scale, suffix), (0, 0))
        if image:
            badge = Image.open(root / f"assets/images/{image}{'@2x' if scale == 2 else ''}.png").convert("RGBA")
            badge = badge.resize((12 * scale, 12 * scale), Image.LANCZOS)
            icon.alpha_composite(badge, (size - 12 * scale, size - 12 * scale))
        icon.save(out / f"{name}-{status}{suffix}.png")
print("ok")
