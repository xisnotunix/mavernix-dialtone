#!/usr/bin/env python3
"""A stand-in for dialtone-core, for trying the window without Discord: answers "restore" with
a signed-in account, a few conversations and friends, and "history" with a short chat.
Everything is made up.

    DIALTONE_CORE=tools/fake-core.py app/build/dialtone
"""
import json
import os
import pathlib
import sys
import time

NOW = int(time.time() * 1000)


def out(event):
    print(json.dumps(event), flush=True)


def user(uid, name):
    return {"id": uid, "name": name, "username": name.lower().replace(" ", "."), "avatar": None}


ME = user("1", "Alex Morgan")
PEOPLE = [user("2", "Jamie Lee"), user("3", "Sam Rivera"), user("4", "Taylor Kim"), user("5", "Jordan Blake")]
CONVERSATIONS = [
    {"id": "100", "kind": "direct", "name": "", "recipients": [PEOPLE[0]], "last_time": NOW - 60_000},
    {"id": "101", "kind": "direct", "name": "", "recipients": [PEOPLE[1]], "last_time": NOW - 3_600_000},
    {"id": "102", "kind": "group", "name": "Weekend trip", "recipients": PEOPLE[1:4], "last_time": NOW - 7_200_000},
    {"id": "103", "kind": "direct", "name": "", "recipients": [PEOPLE[2]], "last_time": NOW - 86_400_000},
]
SERVERS = [
    {"id": "500", "name": "Mavernix Lab", "icon": None, "roles": [["900", "#e67e22", "Mods"]], "categories": [
        {"id": "", "name": "", "channels": [{"id": "600", "name": "announcements", "kind": 5}]},
        {"id": "510", "name": "Text Channels", "channels": [
            {"id": "601", "name": "general", "kind": 0}, {"id": "602", "name": "themes", "kind": 0},
            {"id": "603", "name": "screenshots", "kind": 0}]},
        {"id": "520", "name": "Voice Channels", "channels": [
            {"id": "604", "name": "Lounge", "kind": 2}, {"id": "605", "name": "Gaming", "kind": 2}]},
    ]},
    {"id": "501", "name": "Retro Computing", "icon": None, "categories": [
        {"id": "530", "name": "Text Channels", "channels": [{"id": "610", "name": "mac-os-x", "kind": 0},
                                                                    {"id": "611", "name": "help-forum", "kind": 15}]}]},
    {"id": "502", "name": "Weekend Club", "icon": None, "categories": [
        {"id": "540", "name": "Text Channels", "channels": [{"id": "620", "name": "plans", "kind": 0}]}]},
]
THREADS = {
    "601": [{"id": "1000", "name": "Dock icons", "kind": 11, "joined": True, "count": 5, "last_time": NOW - 600_000},
            {"id": "702", "name": "Swap meet", "kind": 11, "joined": False, "count": 2, "last_time": NOW - 900_000}],
    "611": [{"id": "710", "name": "How do I dump old ROM chips?", "kind": 11, "joined": False, "count": 14, "last_time": NOW - 300_000}],
}
POSTS = [
    ("710", "How do I dump old ROM chips?", ["Solved"], "Jamie Lee", "A cheap programmer will do for most of them", 14, 5),
    ("711", "Which CRT is worth saving?", ["Question"], "Sam Rivera", "Keep the one with the flat tube", 8, 90),
    ("712", "Yellowed plastic: what worked for me", ["Guide", "Photos"], "Taylor Kim", "Two days in the sun with peroxide", 31, 1500),
    ("713", "Looking for a 1989 keyboard manual", [], "Alex Morgan", "Found a scan, sending it tonight", 5, 5800),
]


def forum(channel):
    return {"event": "forum", "channel": channel, "loading": False, "more": False, "error": None, "can_post": True, "needs_tag": True,
            "tags": [{"id": "1", "name": "Question"}, {"id": "2", "name": "Guide"}, {"id": "3", "name": "Solved"}],
            "posts": [{"id": i, "name": n, "tags": t, "author": a, "text": x, "count": c, "last_time": NOW - m * 60_000, "picture": None}
                      for i, n, t, a, x, c, m in POSTS]}


SERVER_CHAT = [
    (PEOPLE[2], "Sea Lion's new dock icons are up in #themes", 40),
    (PEOPLE[3], "They look exactly like 10.9, nice", 35),
    (ME, "Pushing the App Store glyphs tonight", 30),
]
CHAT = [
    (PEOPLE[0], "Hey! Did you get the photos from Saturday?", 18),
    (ME, "Yes, they came out great", 17),
    (ME, "The one by the lake is my favourite", 17),
    (PEOPLE[0], "Same :) I'll send the rest tonight", 16),
    (PEOPLE[0], "Also, call later? https://example.com/plan (coffee) 😂", 2),
]


def message(index, author, text, minutes_ago, channel="100"):
    return {"id": str(1000 + index), "channel": channel, "author": author, "text": text,
            "time": NOW - minutes_ago * 60_000, "edited": False, "kind": 0, "attachments": []}


for line in sys.stdin:
    try:
        request = json.loads(line)
    except ValueError:
        continue
    cmd = request.get("cmd")
    if cmd == "restore":
        out({"event": "connecting"})
        out({"event": "ready", "user": ME, "conversations": CONVERSATIONS, "servers": SERVERS})
        out({"event": "friends", "friends": [dict(p, note="") for p in PEOPLE]})
        out({"event": "people", "conversations": CONVERSATIONS, "requests": [{"user": PEOPLE[3], "incoming": True}]})
        out({"event": "unread", "channels": {"610": [True, 3, 1], "601": [True, 2, 0]}})
        out({"event": "threads", "parents": THREADS})
        out({"event": "rooms", "channels": {"100": [{"user": "2", "muted": False, "video": False, "streaming": False}], "605": [{"user": "3", "muted": False, "video": False, "streaming": False},
                                                     {"user": "4", "muted": True, "video": False, "streaming": False}]}})
        out({"event": "presence", "updates": [
            {"user": "2", "status": "online", "mood": "Back from the lake"},
            {"user": "3", "status": "idle"},
            {"user": "4", "status": "dnd", "mood": "Working"},
            {"user": "5", "status": "offline"},
        ]})
    elif cmd == "history":
        channel = request.get("channel")
        chat = CHAT if channel == "100" else SERVER_CHAT if channel in ("601", "1000", "710") else []
        messages = [message(i, a, t, m, channel) for i, (a, t, m) in enumerate(chat)]
        if channel == "601":
            messages[1]["stickers"] = [{"id": "1", "name": "Wave", "format": 3, "url": None},
                                       {"id": "2", "name": "Echo", "format": 1, "url": str(pathlib.Path(__file__).resolve().parent.parent / "assets/extra/EchoAvatar.png")}]
        if channel == "100" and messages:
            # a reply with a reaction, and a file
            messages[3]["reply_to"] = messages[2]["id"]
            messages[3]["reactions"] = [{"emoji": "😍", "count": 2, "me": True}, {"emoji": "👍", "count": 1, "me": False}]
            messages[4]["embeds"] = [{"kind": "video", "url": "https://example.com/plan", "title": "Weekend plan: the lake and back",
                                      "description": "Two days, one tent, too many photos :)", "provider": "Example Video",
                                      "color": "#ff0000", "video": True,
                                      "image": str(pathlib.Path(__file__).resolve().parent.parent / "assets/extra/EchoAvatar.png")}]
            messages.append(dict(message(len(messages), PEOPLE[0], "", 1, channel),
                                 attachments=[{"filename": "Saturday photos.zip", "type": "application/zip", "size": 48213000, "url": "https://example.com/p.zip"}]))
        out({"event": "history", "channel": channel, "older": False, "messages": list(reversed(messages))})
    elif cmd == "forum":
        out(forum(request.get("channel")))
    elif cmd in ("new_post", "new_thread"):
        out({"event": "thread_created", "parent": request["channel"], "id": str(int(time.time())), "name": request.get("title") or request.get("name")})
    elif cmd == "call":
        # a made-up call: it rings, then is answered, and the other side talks
        channel = request.get("channel")
        conversation = next((c for c in CONVERSATIONS if c["id"] == channel), None)
        people = [ME] + (conversation["recipients"] if conversation else PEOPLE[:2])
        def report(phase, connected, speaking):
            out({"event": "call", "incoming": None, "speaking": speaking, "active": {
                "channel": channel, "guild": None, "phase": phase, "muted": False, "deafened": False, "camera": False,
                "connected_ms": connected, "error": None,
                "participants": [{"user": p["id"], "muted": False, "deafened": False, "video": False, "streaming": False}
                                 for p in (people if phase == "Connected" else [ME])]}})
        report("Ringing", None, [])
        time.sleep(1)
        report("Connected", 0, [people[1]["id"]] if len(people) > 1 else [])
        if os.environ.get("DIALTONE_FAKE_VIDEO") and len(people) > 1:
            # their camera on, with a made-up picture
            picture = str(pathlib.Path(__file__).resolve().parent.parent / "assets/extra/EchoAvatar.png")
            out({"event": "call", "incoming": None, "speaking": [], "active": {
                "channel": channel, "guild": None, "phase": "Connected", "muted": False, "deafened": False, "camera": True,
                "connected_ms": 0, "error": None,
                "participants": [{"user": p["id"], "muted": False, "deafened": False, "video": p is not ME, "streaming": p is not ME}
                                 for p in people]}})
            out({"event": "frame", "kind": "camera", "user": people[1]["id"], "n": 1, "path": picture})
            out({"event": "frame", "kind": "self", "user": "self", "n": 1, "path": picture})
    elif cmd == "members":
        out({"event": "members", "channel": request.get("channel"), "total": 5, "rows": [
            {"group": "Mods", "count": 1},
            {"user": PEOPLE[2], "roles": ["900"], "status": "online"},
            {"group": "Online", "count": 2},
            {"user": PEOPLE[0], "roles": [], "status": "online"}, {"user": PEOPLE[1], "roles": [], "status": "idle"},
            {"group": "Offline", "count": 1},
            {"user": PEOPLE[3], "roles": [], "status": "offline"}]})
    elif cmd == "hang_up":
        out({"event": "call", "incoming": None, "active": None, "speaking": []})
    elif cmd == "send":
        out({"event": "send_result", "nonce": request.get("nonce"), "ok": True,
             "message": dict(message(int(time.time()), ME, request.get("text", ""), 0, request.get("channel")),
                             nonce=request.get("nonce"))})
