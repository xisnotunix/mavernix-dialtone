#!/bin/sh
# Downloads Serein at the commit Dialtone is made for into core/serein, applies Dialtone's
# changes and adds dialtone-core to it. SEREIN_URL may name another copy (a local clone).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
commit=6d1fa13f776545492a0250ca3973c54890d8a286
[ ! -e "$here/serein" ] || { echo "core/serein is already there" >&2; exit 1; }
git clone --no-checkout "${SEREIN_URL:-https://github.com/ViceVerse-cz/Serein}" "$here/serein"
git -C "$here/serein" checkout -q --detach "$commit"
git -C "$here/serein" apply "$here/serein.patch"
mkdir -p "$here/serein/apps/dialtone-core"
ln -s ../../../dialtone-core/Cargo.toml "$here/serein/apps/dialtone-core/Cargo.toml"
mkdir "$here/serein/apps/dialtone-core/src"
ln -s ../../../../dialtone-core/src/main.rs "$here/serein/apps/dialtone-core/src/main.rs"
# the parts of Serein's desktop app the core uses as they are
for part in app_settings.rs cache.rs connection.rs game_activity game_activity.rs gpu_video.rs screen.rs \
            spotify.rs toggle_setting.rs uploads.rs voice.rs watch.rs; do
    ln -s "../../desktop/src/$part" "$here/serein/apps/dialtone-core/src/$part"
done
echo "core/serein is ready"
