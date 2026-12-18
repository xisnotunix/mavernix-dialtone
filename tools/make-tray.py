#!/usr/bin/env python3
"""The menu bar (tray) icons: Dialtone's receiver (TrayGlyph, from make-glyphs.py) with the
presence in the corner. Writes assets/extra/Tray-<status>.png (22 px) and @2x."""
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent.parent
out = root / "assets/extra"

presence = {"online": "PresenceOnline", "idle": "PresenceAway", "dnd": "PresenceDoNotDisturb",
            "invisible": "PresenceOffline", "offline": "PresenceOffline", "plain": None}
for status, image in presence.items():
    for scale, suffix in [(1, ""), (2, "@2x")]:
        size = 22 * scale
        icon = Image.new("RGBA", (size, size))
        body = Image.open(out / f"TrayGlyph{suffix}.png").convert("RGBA")
        icon.alpha_composite(body, (0, 0))
        if image:
            badge = Image.open(root / f"assets/images/{image}{'@2x' if scale == 2 else ''}.png").convert("RGBA")
            badge = badge.resize((12 * scale, 12 * scale), Image.LANCZOS)
            icon.alpha_composite(badge, (size - 12 * scale, size - 12 * scale))
        icon.save(out / f"Tray-{status}{suffix}.png")
print("ok")
