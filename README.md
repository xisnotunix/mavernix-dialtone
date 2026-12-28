<p align="center"><img src="docs/logo.png" alt="Dialtone" width="420"></p>

# Mavernix Dialtone

A Discord client for Linux with the look of a 2013 Mac messenger: direct messages, servers,
group chats, voice and video calls, screen sharing. With KDE Connect and Bluetooth it also shows
your phone's SMS and calls.

> **Work in progress (0.2).** A personal project put out early: some of it is unfinished and things
> break. Releases are source only. See [State](#state-2026-12-28) before you build it.

**Not affiliated with, endorsed by or sponsored by Microsoft, Skype or Discord.** Skype is a
trademark of Microsoft; Discord is a trademark of Discord Inc.

> **Your account is at risk.** Discord's terms don't allow third-party clients for ordinary
> accounts, and it may suspend accounts that use them. Use Dialtone at your own risk.

![A conversation](docs/chat.png)
![A call](docs/call.png)

Everyone in these pictures is made up. The artwork in them is Skype 6.1's and belongs to Microsoft.

## What it can do now

**Messages**
- direct messages, group chats, and the text channels of your servers
- send, reply, quote, edit and remove messages; send files, also by dropping them on the chat
- Skype's animated emoticons, which also stand in for ordinary emoji
- reactions, link previews, searching in a conversation
- unread counts, "is typing", favourites, history
- threads and forums: reading them, answering, starting a thread or a post
- stickers others send (animated Lottie ones show as their name)

**Calls**
- voice calls: one to one, in groups, and in servers' voice channels
- video and screen sharing with the computer's sound
- the incoming call panel, and a small call window while you are in another app
- choice of microphone and speakers, noise suppression, and an echo test

**People and servers**
- contacts as pictures or as a list, and your own contact lists; adding friends and answering requests
- profiles, editing your own, your status and mood
- members of a server, joining one by invite

**Your phone** (optional)
- calls through the computer over Bluetooth
- reading SMS with KDE Connect, and sending them

**On the desktop**
- sign-in by QR code or password, with two-step verification
- menu bar icon, global menu, notifications, start at login
- a sound, a notification or spoken words for each kind of event (Preferences › Notifications › Details)
- Skype's name and icon instead of Dialtone's, if you prefer them

**Not there yet:** holding a call or taking a second one, sending stickers. "Add Credit" does nothing.

## State (2026-12-28)

Known problems:

- Joining a voice call has sometimes hung on "Connecting".
- The sign-in and call screens still show the Skype logo from your copy of it.
- It is made for the [Mavernix](https://github.com/Mavernix/mavernix) desktop on Arch Linux and
  hasn't been tried elsewhere.

## What you need to bring

Dialtone's pictures, sounds and chat style are those of Skype 6.1 for Mac. They belong to
Microsoft and are **not in this repository**: you need the Skype 6.1 disk image, 6.1.0.2295. The
Internet Archive keeps it as Skype's own site served it in January 2013:
[Skype_6.1.0.2295.dmg](https://web.archive.org/web/20130113152022/http://download.skype.com/macosx/Skype_6.1.0.2295.dmg) (39 MB).

`setup.sh` checks that it is the same file (SHA-256
`e562e6267e57ab1c20780225dc91ab8c492e1bf930246aad1554ba288330bba6`).

## Build

Needs Qt 6 (Quick, Multimedia, DBus), LayerShellQt, CMake, Rust, and for the setup
7-Zip, ffmpeg and Python with Pillow. Serein's own build requirements apply to the core.

```sh
./setup.sh path/to/Skype_6.1.dmg      # takes the resources out of your copy

core/get-serein.sh                    # downloads Serein, applies core/serein.patch
(cd core/serein && cargo build --profile fast -p dialtone-core)

cmake -S app -B app/build -DDIALTONE_WEB_CHAT=OFF && cmake --build app/build
app/build/dialtone
```

`DIALTONE_WEB_CHAT=OFF` draws conversations natively. `ON` shows them as Skype's own web page in Qt
WebEngine, as 0.1 did; it needs that module and takes far more memory.

`setup.sh` takes a checkout of [Skymu](https://github.com/TheSkymuTeam/Skymu) as an optional second
argument, for emoticons newer than Skype 6's. For a launcher:

```sh
sed "s|@DIR@|$PWD|" dialtone.desktop.in > ~/.local/share/applications/dialtone.desktop
```

The launcher also gives the menu bar and the Dock the program's name. On Mavernix, add
`"dialtone"` to `joined_tool_bar_apps` in `~/.config/mavernix/plain.json` so that the title bar and
the strip under it are one, as they were in Skype 6; it takes effect at the next login.

Dialtone runs from this folder. `packaging/arch` makes an Arch package of it for your own computers;
what `setup.sh` took from Skype is inside, so don't pass that package on.

The program calls itself Dialtone. If you would rather see the old name and icon on your own
computer, tick Preferences › General › "Use Skype's name and icon": it changes the windows, menus,
menu bar, notifications and the launcher.

To try the window without Discord: `DIALTONE_CORE=$PWD/tools/fake-core.py app/build/dialtone`

## How it fits together

- `app/`: the window (Qt Quick, C++).
- `core/dialtone-core/`: a program without a window that talks to Discord and speaks JSON lines
  with `app/`. It is built inside Serein.
- `core/serein.patch`: the changes to Serein it needs.
- `tools/`: what `setup.sh` runs, and a stand-in core for testing.

Comments that mention `reference/` point to screenshots that are not published.

## Licence and credits

Dialtone is under the [GNU AGPL 3.0 or later](LICENSE).

- [Serein](https://github.com/ViceVerse-cz/Serein), the Discord client the core is built on: MIT or
  Apache 2.0 (`LICENSES/`). `core/serein.patch` is a modification of it, under the same terms.
- [Skymu](https://github.com/TheSkymuTeam/Skymu): `data/emoji.json` comes from its
  `EmojiDictionary` (AGPL 3.0).
