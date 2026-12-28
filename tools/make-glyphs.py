#!/usr/bin/env python3
"""Dialtone's own pictures, drawn into assets/extra (nothing here is taken from anyone's app):
Dialtone.png: the program's icon. EchoAvatar, CallShareScreen(On), SearchFieldGlass, PrefsGeneral,
PrefsAdvanced.
chat-style/filetypes: a page for each kind of file sent.
SourceServers(.png, @2x, Selected): the Servers tab, a stack of three servers, flat
#6e7887 like SourceContacts/SourceHistory, white when selected.
"""
import math
import sys
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / "assets" / "extra"
OUT.mkdir(parents=True, exist_ok=True)


def servers(scale, colour):
    big = 8
    size = 32 * scale * big
    image = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(image)
    unit = size / 32
    # three rounded slabs, each with a small light in it
    for row in range(3):
        top = (7 + row * 6.5) * unit
        draw.rounded_rectangle([7 * unit, top, 25 * unit, top + 5 * unit], radius=1.6 * unit, fill=255)
        draw.ellipse([20 * unit, top + 1.6 * unit, 21.8 * unit, top + 3.4 * unit], fill=0)
        draw.rectangle([9.5 * unit, top + 2.1 * unit, 15 * unit, top + 2.9 * unit], fill=0)
    mask = image.resize((32 * scale, 32 * scale), Image.LANCZOS)
    glyph = Image.new("RGBA", mask.size, colour + (0,))
    glyph.putalpha(mask)
    return glyph


def general(scale):
    """Preferences › General: a light switch on a plate, as OS X's General pane icon."""
    big = 8
    size = 32 * scale * big
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    u = size / 32
    # the plate: light grey, rounded, a darker edge
    draw.rounded_rectangle([9 * u, 3 * u, 23 * u, 29 * u], radius=2.5 * u, fill=(214, 214, 214, 255), outline=(120, 120, 120, 255), width=int(0.8 * u))
    draw.rounded_rectangle([10 * u, 4 * u, 22 * u, 15 * u], radius=2 * u, fill=(238, 238, 238, 255))
    # the toggle, up, and the screws
    draw.rounded_rectangle([13 * u, 8 * u, 19 * u, 21 * u], radius=1.5 * u, fill=(245, 245, 245, 255), outline=(105, 105, 105, 255), width=int(0.8 * u))
    draw.rectangle([13.6 * u, 8.6 * u, 18.4 * u, 13 * u], fill=(255, 255, 255, 255))
    for y in (5.2, 25.6):
        draw.ellipse([15 * u, y * u, 17 * u, (y + 2) * u], fill=(140, 140, 140, 255))
    return image.resize((32 * scale, 32 * scale), Image.LANCZOS)


def advanced(scale):
    """Preferences › Advanced: a gear."""
    big = 8
    size = 32 * scale * big
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    u = size / 32
    edge, body = (105, 105, 105, 255), (190, 190, 190, 255)
    for grow, colour in ((0.7, edge), (0, body)):
        for tooth in range(10):
            angle = math.tau * tooth / 10
            along, across = (math.cos(angle), math.sin(angle)), (-math.sin(angle), math.cos(angle))
            corners = [(8, -2.3 - grow), (13 + grow, -1.6 - grow), (13 + grow, 1.6 + grow), (8, 2.3 + grow)]
            draw.polygon([((16 + r * along[0] + w * across[0]) * u, (16 + r * along[1] + w * across[1]) * u) for r, w in corners], fill=colour)
        draw.ellipse([(6 - grow) * u, (6 - grow) * u, (26 + grow) * u, (26 + grow) * u], fill=colour)
    draw.ellipse([8.5 * u, 8.5 * u, 23.5 * u, 23.5 * u], fill=(226, 226, 226, 255), outline=(150, 150, 150, 255), width=int(0.6 * u))
    draw.ellipse([12.2 * u, 12.2 * u, 19.8 * u, 19.8 * u], fill=edge)
    draw.ellipse([13 * u, 13 * u, 19 * u, 19 * u], fill=(0, 0, 0, 0))
    return image.resize((32 * scale, 32 * scale), Image.LANCZOS)


for scale, suffix in ((1, ""), (2, "@2x")):
    advanced(scale).save(OUT / ("PrefsAdvanced%s.png" % suffix))
    general(scale).save(OUT / ("PrefsGeneral%s.png" % suffix))
    servers(scale, (110, 120, 135)).save(OUT / ("SourceServers%s.png" % suffix))
    servers(scale, (255, 255, 255)).save(OUT / ("SourceServersSelected%s.png" % suffix))

def handset(size):
    """A telephone receiver, tilted, as a mask."""
    big = size * 4
    mask = Image.new("L", (big, big), 0)
    draw = ImageDraw.Draw(mask)
    u = big / 100
    draw.arc([12 * u, 34 * u, 88 * u, 110 * u], 200, 340, fill=255, width=int(13 * u))
    for x in (9, 69):
        draw.rounded_rectangle([x * u, 50 * u, (x + 22) * u, 72 * u], radius=6 * u, fill=255)
    return mask.rotate(45, Image.BICUBIC, center=(50 * u, 53 * u)).resize((size, size), Image.LANCZOS)


def app_icon(size=512):
    """The receiver in white on a glossy blue rounded square."""
    big = size * 2
    u = big / 100
    shape = Image.new("L", (big, big), 0)
    ImageDraw.Draw(shape).rounded_rectangle([5 * u, 5 * u, 95 * u, 95 * u], radius=20 * u, fill=255)
    ramp = Image.linear_gradient("L").resize((big, big))
    icon = Image.composite(Image.new("RGBA", (big, big), (18, 96, 190, 255)), Image.new("RGBA", (big, big), (104, 190, 250, 255)), ramp)
    gloss = Image.new("L", (big, big), 0)
    ImageDraw.Draw(gloss).ellipse([-30 * u, -60 * u, 130 * u, 48 * u], fill=46)
    icon.paste((255, 255, 255, 255), (0, 0), gloss)
    phone = Image.new("L", (big, big), 0)
    receiver = handset(int(72 * u))
    receiver = receiver.crop(receiver.getbbox())
    phone.paste(receiver, ((big - receiver.width) // 2, (big - receiver.height) // 2))
    shadow = ImageChops.offset(phone, 0, int(1.5 * u)).filter(ImageFilter.GaussianBlur(1.5 * u)).point(lambda v: v * 0.45)
    icon.paste((0, 30, 80, 255), (0, 0), shadow)
    icon.paste((255, 255, 255, 255), (0, 0), phone)
    icon.putalpha(shape)
    return icon.resize((size, size), Image.LANCZOS)


def echo():
    """Echo's picture: a headset on pale blue."""
    u = 8
    image = Image.new("RGBA", (128 * u, 128 * u), (170, 218, 232, 255))
    draw = ImageDraw.Draw(image)
    white = (255, 255, 255, 255)
    draw.arc([34 * u, 30 * u, 94 * u, 90 * u], 180, 360, fill=white, width=6 * u)
    for x in (33, 82):
        draw.rounded_rectangle([x * u, 58 * u, (x + 13) * u, 84 * u], radius=5 * u, fill=white)
    draw.arc([50 * u, 62 * u, 94 * u, 100 * u], 0, 90, fill=white, width=4 * u)
    draw.rounded_rectangle([60 * u, 94 * u, 76 * u, 102 * u], radius=4 * u, fill=white)
    return image.resize((256, 256), Image.LANCZOS)


def share(scale, colour):
    """Two overlapping screens."""
    u = 8 * scale
    image = Image.new("RGBA", (20 * u, 18 * u), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle([2 * u, 6 * u, 13 * u, 15 * u], radius=2 * u, outline=colour, width=int(1.8 * u))
    draw.rounded_rectangle([6 * u, 2 * u, 18 * u, 11 * u], radius=2 * u, fill=(0, 0, 0, 0), outline=colour, width=int(1.8 * u))
    return image.resize((20 * scale, 18 * scale), Image.LANCZOS)


def glass():
    u = 8
    image = Image.new("RGBA", (15 * u, 15 * u), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.ellipse([2 * u, 2 * u, 10 * u, 10 * u], outline=(115, 115, 115, 255), width=int(1.4 * u))
    draw.line([9 * u, 9 * u, 13 * u, 13 * u], fill=(115, 115, 115, 255), width=int(1.8 * u))
    return image.resize((15, 15), Image.LANCZOS)


def page(kind):
    """A sheet with a folded corner and a plain sign for what is in it."""
    u = 8
    image = Image.new("RGBA", (64 * u, 64 * u), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    edge, ink = (150, 150, 150, 255), (90, 130, 180, 255)
    draw.polygon([(12 * u, 4 * u), (40 * u, 4 * u), (52 * u, 16 * u), (52 * u, 60 * u), (12 * u, 60 * u)], fill=(250, 250, 250, 255), outline=edge, width=u)
    draw.polygon([(40 * u, 4 * u), (40 * u, 16 * u), (52 * u, 16 * u)], fill=(222, 222, 222, 255), outline=edge, width=u)
    if kind == "archive":
        for row in range(8):
            x = 29 if row % 2 else 32
            draw.rectangle([x * u, (20 + row * 4) * u, (x + 3) * u, (23 + row * 4) * u], fill=ink)
    elif kind == "audio":
        draw.ellipse([22 * u, 42 * u, 31 * u, 50 * u], fill=ink)
        draw.line([30 * u, 46 * u, 30 * u, 25 * u, 41 * u, 29 * u], fill=ink, width=2 * u)
    elif kind == "image":
        draw.ellipse([19 * u, 24 * u, 26 * u, 31 * u], fill=ink)
        draw.polygon([(17 * u, 50 * u), (30 * u, 34 * u), (37 * u, 42 * u), (41 * u, 38 * u), (47 * u, 50 * u)], fill=ink)
    elif kind == "video":
        draw.polygon([(24 * u, 25 * u), (44 * u, 37 * u), (24 * u, 49 * u)], fill=ink)
    elif kind == "pdf":
        for y in (25, 32, 39, 46):
            draw.rectangle([19 * u, y * u, (45 if y < 46 else 34) * u, (y + 2) * u], fill=ink)
    return image.resize((64, 64), Image.LANCZOS)


app_icon().save(OUT / "Dialtone.png")
echo().save(OUT / "EchoAvatar.png")
glass().save(OUT / "SearchFieldGlass.png")
for scale, suffix in ((1, ""), (2, "@2x")):
    share(scale, (255, 255, 255, 255)).save(OUT / ("CallShareScreen%s.png" % suffix))
    share(scale, (122, 200, 60, 255)).save(OUT / ("CallShareScreenOn%s.png" % suffix))
    # the menu bar's glyph, which make-tray.py puts the presence on
    glyph = Image.new("RGBA", (18 * scale, 18 * scale), (30, 30, 30, 0))
    glyph.putalpha(handset(18 * scale))
    glyph.save(OUT / ("TrayGlyph%s.png" % suffix))
types = OUT.parent.parent / "chat-style" / "filetypes"
types.mkdir(parents=True, exist_ok=True)
for kind in ("archive", "audio", "file", "image", "pdf", "video"):
    page(kind).save(types / (kind + ".png"))
print("drawn into", OUT, "and", types)
