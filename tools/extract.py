#!/usr/bin/env python3
"""Takes the pictures, sounds and chat style the window needs out of Skype 6.1 for Mac:

    assets/images/   every picture of Resources (with @2x), as is
    assets/login/    the pictures of its sign-in page
    assets/icons/    the .icns icons, as PNGs of each size
    assets/sounds/   the sounds (.m4a), plus .ogg copies Qt plays anywhere
    assets/fonts/    the fonts it shipped
    chat-style/      the chat view: HTML templates, CSS, JS, graphics

    extract.py path/to/Skype.app

None of this belongs to Dialtone and none of it may be committed (.gitignore keeps it out).
Needs Pillow and ffmpeg. setup.sh runs it for you.
"""
import shutil
import subprocess
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
PROJECT = HERE.parent
APP = Path(sys.argv[1]) if len(sys.argv) > 1 else sys.exit("usage: extract.py path/to/Skype.app")
RES = APP / "Contents" / "Resources"


def copy_tree(source, target):
    if source.exists():
        shutil.copytree(source, target, dirs_exist_ok=True)


# --- pictures, icons, sounds, fonts, web parts

def assets():
    images = PROJECT / "assets" / "images"
    images.mkdir(parents=True, exist_ok=True)
    for path in RES.glob("*.png"):
        shutil.copy2(path, images / path.name)
    for path in RES.glob("*.gif"):
        shutil.copy2(path, images / path.name)
    copy_tree(RES / "WebLogin" / "images", PROJECT / "assets" / "login")
    copy_tree(RES / "Fonts", PROJECT / "assets" / "fonts")
    copy_tree(RES / "Sounds", PROJECT / "assets" / "sounds")
    copy_tree(RES / "ChatStyles" / "Panamericana.SkypeChatStyle" / "Contents" / "Resources", PROJECT / "chat-style")

    icons = PROJECT / "assets" / "icons"
    icons.mkdir(parents=True, exist_ok=True)
    try:
        from PIL import Image
        for path in RES.glob("*.icns"):
            image = Image.open(path)
            for w, h, scale in sorted(image.info.get("sizes", [])):
                try:
                    image.size = (w, h)
                    image.load(scale=scale)
                    image.save(icons / ("%s_%dx%d%s.png" % (path.stem, w, h, "@2x" if scale == 2 else "")))
                except Exception as error:
                    print("icon", path.name, (w, h, scale), error, file=sys.stderr)
    except ImportError:
        for path in RES.glob("*.icns"):
            shutil.copy2(path, icons / path.name)

    if shutil.which("ffmpeg"):
        for path in (PROJECT / "assets" / "sounds").glob("*.m4a"):
            target = path.with_name(path.stem.strip() + ".ogg")
            if not target.exists():
                subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", str(path), "-c:a", "libvorbis", "-q:a", "5", str(target)])


if __name__ == "__main__":
    if not RES.is_dir():
        sys.exit("no Skype.app at %s" % APP)
    assets()
    print("resources written into", PROJECT)
