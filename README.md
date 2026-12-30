<p align="center"><img src="docs/logo.png" alt="Dialtone" width="420"></p>

# Mavernix Dialtone

A Discord client for Linux with the look of a 2013 Mac messenger: direct messages, servers,
group chats, voice and video calls, screen sharing. With KDE Connect and Bluetooth it also shows
your phone's SMS and calls.

> **Work in progress (0.3).** A personal project put out early: some of it is unfinished and things
> break. See [State](#state-2026-12-30) before you install it.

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
- mentioning people with `@` and channels with `#`, chosen from a list as you type
- pasting a picture from the clipboard, with a caption
- Discord's formatting: bold, italics, code, quotes, lists, links, spoilers
- Skype's animated emoticons, which also stand in for ordinary emoji
- reactions, link previews, pinned messages, finding and searching in a conversation
- unread counts, "is typing", favourites, history
- threads and forums: reading them, answering, starting a thread or a post
- stickers: sending your servers' own, and seeing those others send (animated Lottie ones show as their name)

**Calls**
- voice calls: one to one, in groups, and in servers' voice channels
- video and screen sharing with the computer's sound
- a volume for each person, muting someone for yourself, turning the sound off
- answering a second call, which ends the first
- the incoming call panel, and a small call window while you are in another app
- choice of microphone and speakers, noise suppression, and an echo test

**People and servers**
- contacts as pictures or as a list, and your own contact lists; adding friends and answering requests
- profiles, editing your own, your status and mood
- renaming, blocking and removing contacts
- members of a server, joining one by invite, leaving one

**Your phone** (optional)
- calls through the computer over Bluetooth
- reading SMS with KDE Connect, and sending them

**On the desktop**
- sign-in by QR code or password, with two-step verification
- menu bar icon, global menu, notifications, start at login
- Do Not Disturb, conversations and servers muted in Discord, and settings for each conversation
- no pop-ups while you share your screen
- a sound, a notification or spoken words for each kind of event (Preferences › Notifications › Details)
- Skype's name and icon instead of Dialtone's, if you prefer them

**Not there yet:** holding a call, push to talk, servers' own emoji, playing videos in the chat. "Add
Credit" does nothing.

## State (2026-12-30)

Known problems:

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

## Install on Arch Linux

Download the package from [Releases](https://github.com/xisnotunix/mavernix-dialtone/releases/latest)
and the Skype image above, then run in the folder they are in:

```sh
sudo pacman -U ./dialtone-0.3-1-x86_64.pkg.tar.zst
dialtone-setup Skype_6.1.0.2295.dmg
```

The second command takes the pictures and sounds out of the image. Run it again when you update
from an earlier version: a new one can need pictures the last one didn't take.

## Build

Needs Qt 6 (Quick, Multimedia, DBus), LayerShellQt, CMake, Rust, and for the setup
7-Zip, ffmpeg and Python with Pillow. Serein's own build requirements apply to the core.

```sh
./setup.sh path/to/Skype_6.1.dmg      # takes the resources out of your copy

core/get-serein.sh                    # downloads Serein, applies core/serein.patch
(cd core/serein && cargo build --profile fast -p dialtone-core)

cmake -S app -B app/build && cmake --build app/build
app/build/dialtone
```

`setup.sh` takes a checkout of [Skymu](https://github.com/TheSkymuTeam/Skymu) as an optional second
argument, for emoticons newer than Skype 6's. For a launcher:

```sh
sed "s|@DIR@|$PWD|" dialtone.desktop.in > ~/.local/share/applications/dialtone.desktop
```

The program calls itself Dialtone. If you would rather see the old name and icon on your own
computer, tick Preferences › General › "Use Skype's name and icon": it changes the windows, menus,
menu bar, notifications and the launcher.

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
