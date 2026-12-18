#!/bin/sh
# setup.sh Skype_6.1.dmg [Skymu checkout]
# Takes the pictures, sounds and chat style out of your own copy of Skype 6.1 for Mac and puts
# them where Dialtone looks (assets/, chat-style/). Downloads nothing.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
known=e562e6267e57ab1c20780225dc91ab8c492e1bf930246aad1554ba288330bba6
[ $# -ge 1 ] && [ -f "$1" ] || { echo "usage: ./setup.sh path/to/Skype_6.1.dmg [path/to/Skymu]" >&2; exit 2; }
for tool in 7z ffmpeg python3 sha256sum; do
    command -v "$tool" >/dev/null || { echo "setup: $tool is needed" >&2; exit 1; }
done
python3 -I -c 'import PIL' 2>/dev/null || { echo "setup: Pillow (python-pillow) is needed" >&2; exit 1; }

[ "$(sha256sum "$1" | cut -d' ' -f1)" = "$known" ] || echo "setup: not the image Dialtone was made with (6.1.0.2295); checking its version"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
7z x -y -bso0 -bsp0 "-o$work" "$1" 'Skype/Skype.app/Contents/Info.plist' 'Skype/Skype.app/Contents/Resources' \
    || { echo "setup: the disk image could not be unpacked" >&2; exit 1; }
app=$work/Skype/Skype.app
[ -f "$app/Contents/Info.plist" ] || { echo "setup: no Skype.app in this image" >&2; exit 1; }
version=$(python3 -I -c 'import plistlib,sys; print(plistlib.load(open(sys.argv[1],"rb"))["CFBundleShortVersionString"])' "$app/Contents/Info.plist")
case $version in 6.1|6.1.*) ;; *) echo "setup: this is Skype $version; 6.1 is needed" >&2; exit 1 ;; esac

python3 -I "$here/tools/extract.py" "$app"
python3 -I "$here/tools/make-glyphs.py"
python3 -I "$here/tools/make-tray.py"
if [ $# -ge 2 ]; then python3 -I "$here/tools/make-emoticons.py" "$app" "$2"
else python3 -I "$here/tools/make-emoticons.py" "$app"; fi
echo "setup: done"
