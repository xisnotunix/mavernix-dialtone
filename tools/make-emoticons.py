#!/usr/bin/env python3
"""Skype 6's emoticons for the chat and the picker, plus Skymu's reading of Unicode emoji.

Writes chat-style/emoticons/ (one picture strip per emoticon), chat-style/emoticons.css and
assets/emoticons.json:
  set:     Skype 6's own (Emoticons.plist), in its order: id, name, shortcuts, visible
  unicode: an emoji (as text) -> the emoticon it reads as (Skymu's EmojiDictionary); one Skype 6
           had is drawn with Skype 6's picture, a later one with Skymu's, if its checkout is given;
           without one it stays an ordinary emoji
"""
import json, plistlib, shutil, sys
from pathlib import Path
from PIL import Image

root = Path(__file__).resolve().parent.parent
app = Path(sys.argv[1]) if len(sys.argv) > 1 else sys.exit("usage: make-emoticons.py path/to/Skype.app [path/to/Skymu checkout]")
plist = plistlib.load(open(app / "Contents/Resources/Emoticons.plist", "rb"))
images = root / "assets/images"
# optional: a checkout of github.com/TheSkymuTeam/Skymu, for the emoticons newer than Skype 6
skymu = Path(sys.argv[2]) / "Skymu" if len(sys.argv) > 2 else None
out = root / "chat-style/emoticons"
shutil.rmtree(out, ignore_errors=True)
out.mkdir(parents=True)

css = ["/* written by tools/make-emoticons.py */",
       "span.emo { display:inline-block; width:20px; height:20px; vertical-align:bottom; margin:1px 0;",
       "  background-repeat:no-repeat; background-size:20px auto; color:transparent; font-size:0;",
       "  animation: emo-play var(--t) steps(var(--n)) infinite; }",
       "@keyframes emo-play { from { background-position-y:0 } to { background-position-y: calc(-20px * var(--n)) } }"]

def add(ident, source, width):
    strip = Image.open(source)
    frames = max(1, strip.height // 20)
    if width != 20:  # Skymu's are 22 wide: keep the middle 20
        strip = strip.crop(((width - 20) // 2, 0, (width - 20) // 2 + 20, frames * 20))
    strip.save(out / f"{ident}.png")
    seconds = frames / plist.get("AnimationRate", 24)
    css.append(f".emo-{ident} {{ background-image:url(emoticons/{ident}.png); --n:{frames}; --t:{seconds:.2f}s; }}")
    return frames

entries = []
for e in plist["Emoticons"]:
    ident = e["Identifier"]
    animated = images / (e["Destinations"]["Animated"] + ".png")
    static = images / (e["Destinations"]["Static"] + ".png")
    source = animated if animated.exists() else static
    if not source.exists():
        print("no picture for", ident, file=sys.stderr)
        continue
    frames = add(ident, source, 20)
    # the picker shows the frame Skype chose as the emoticon's face
    entries.append({"id": ident, "name": e["Name"], "shortcuts": e["Shortcuts"].get("Skype", []),
                    "visible": bool(e.get("Visible", True)), "frame": min(e.get("FirstFrame", 0), frames - 1)})
known = {e["id"] for e in entries}

names = json.loads((root / "data/emoji.json").read_text())  # from Skymu's EmojiDictionary (AGPL-3.0)
unicode = {}
for code, name in names.items():
    text = "".join(chr(int(part, 16)) for part in code.split("-"))
    if name not in known:
        if skymu is None:
            continue
        picture = skymu / f"Emoji/{name}/views/default_20_anim/index.png"
        if not picture.exists():
            continue
        add(name, picture, Image.open(picture).width)
        known.add(name)
    unicode[text] = name
    # the same emoji written with the text-style selector reads the same
    unicode.setdefault(text + "️", name)

(root / "chat-style/emoticons.css").write_text("\n".join(css) + "\n")
(root / "assets/emoticons.json").write_text(json.dumps({"set": entries, "unicode": unicode}, ensure_ascii=False))
print(len(entries), "Skype emoticons,", len(unicode), "emoji,", len(known), "pictures")
