// What the windows share: who is signed in, the conversations, friends, presence and
// the messages of each conversation, kept from dialtone-core's events. The sign-in window
// shows while nobody is signed in, the main window (Skype 6's "M5" window) after.

import QtQuick
import QtMultimedia
import QtCore
import "markdown.js" as Markdown
import "mentions.js" as Mentions

QtObject {
    id: app
    // a QtObject, not an Item: windows inside an Item wait for the Item's window, which
    // there isn't, and never show

    // "starting" (the saved session is tried), "signedOut", "connecting", "ready"
    property string state: "starting"
    property var me: null
    property var conversations: []
    property var friends: []
    // [{id, name, icon, categories: [{id, name, channels: [{id, name, kind}]}]}]
    property var servers: []
    // channel id -> {channel, server}: where a server's channel is
    property var serverChannels: ({})
    // user id -> "online", "idle", "dnd", "offline"; and user id -> mood text
    property var presence: ({})
    property var moods: ({})
    // channel id -> [messages], oldest first
    property var messages: ({})
    property int messagesRevision: 0
    // channel id -> {user, until}
    property var typing: ({})
    property string loginProblem: ""
    property var mfa: null
    property var qr: null
    property string openChannel: ""
    // what the right side shows: "home", "contacts", or "conversation" (openChannel)
    property string page: "contacts"
    // your own status ("online", "idle", "dnd", "invisible") and mood (Discord's custom status)
    property string myStatus: "online"
    property string myMood: ""
    // user id -> when their mood changed while signed in (ms); unknown for moods already set
    property var moodSince: ({})
    // Skype: "In this mode you will not be notified about incoming calls or messages."
    readonly property bool doNotDisturb: myStatus === "dnd"
    onDoNotDisturbChanged: { ringForCall(); if (!incoming.call?.phone) showIncoming() }
    // no pop-ups about other people: Do Not Disturb, or your screen is being shown to others
    // (then it's what they'd see that matters: sounds go on, they have their own switches)
    readonly property bool noPopups: doNotDisturb || (prefs.stopWhileSharing && sharing && !!activeCall)
    onNoPopupsChanged: if (noPopups) notification.visible = false
    function setStatus(status) {
        myStatus = status
        core.send({ cmd: "presence", status: status })
    }
    function setMood(text) {
        myMood = text
        core.send({ cmd: "presence", mood: text })
    }
    function statusTitle(status) {
        return { online: "Online", idle: "Away", dnd: "Do Not Disturb", invisible: "Invisible", offline: "Offline" }[status] ?? "Offline"
    }

    // channel id -> messages arrived while it wasn't open (Skype's blue counts in Recent)
    property var unread: ({})
    // Discord's own unread state, channel id -> [unread, count, mentions]; matches the other devices
    property var discordUnread: ({})
    // who is in each voice channel / private call: channel id -> [{user, person, muted, video, streaming}]
    property var rooms: ({})
    // friend requests: [{user, incoming}]
    property var requests: []
    property bool requestsKnown: false
    // Preferences: what the core says of the devices, and Discord's privacy settings
    property var audio: null
    // the microphone's level (dB, null when it isn't listened to), while Preferences shows its meter
    property var micLevel: null
    property var privacy: null
    function applyAudio() {
        core.send({ cmd: "audio", input: prefs.audioInput, output: prefs.audioOutput,
                    input_percent: prefs.inputPercent, output_percent: prefs.outputPercent, profile: prefs.voiceProfile, camera: prefs.cameraDevice })
    }
    // a person's voice in a call, for you only (Discord keeps it on each device). The core says
    // what holds now, for the people of the call; null while it can't do this
    function volumeOf(user) {
        const p = (activeCall?.participants ?? []).find(p => p.user === user)
        return p && p.volume !== undefined && user !== me?.id ? { percent: p.volume, muted: !!p.silenced } : null
    }
    function setVolume(user, percent, muted) {
        const kept = JSON.parse(prefs.userVolumes || "{}")
        if (percent === 100 && !muted) delete kept[user]
        else kept[user] = [percent, muted]
        prefs.userVolumes = JSON.stringify(kept)
        core.send({ cmd: "user_volume", user: user, percent: percent, muted: muted })
    }
    function applyVolumes() {
        const kept = JSON.parse(prefs.userVolumes || "{}")
        for (const user in kept) core.send({ cmd: "user_volume", user: user, percent: kept[user][0], muted: kept[user][1] })
    }
    // asked of the window by the menu bar: the open conversation's file dialog / Add People
    signal pinsAsked()
    signal sendFileAsked()
    signal addPeopleAsked()
    signal addContactAsked()
    signal editLastAsked()
    // the main window closes to the menu bar's status item, as Skype stayed running
    property bool mainHidden: false
    function showMain() {
        // (visible is bound to the state: show() would undo that binding)
        mainHidden = false
        const shown = state === "ready" ? main : login
        shown.raise()
        shown.requestActivate()
    }
    // a person's profile (reference/16)
    property string profileUser: ""
    // what Discord says of them: {user, username, bio, pronouns, nick, roles, connections, mutual_*}
    property var profileData: null
    // your own, as it's edited: {loaded, loading, saving, error, name, bio, pronouns}
    property var ownProfile: null
    property string ownProfileProblem: ""
    // a server's channel's people: {channel, total, rows: [{group, count} | {user, roles, status, mood}]}
    property var members: null
    function loadMembers(channel) {
        if (members && members.channel === channel) return
        members = { channel: channel, total: 0, rows: [] }
        core.send({ cmd: "members", channel: channel })
    }
    function showProfile(user, channel) {
        if (!user) return
        profileUser = user
        profileData = null
        core.send({ cmd: "profile", user: user, channel: channel ?? (serverChannels[openChannel] ? openChannel : "") })
        page = "profile"
        showMain()
    }
    // quitting plays Skype's goodbye first, as it did on the Mac, then ends
    property bool quitting: false
    function quit() {
        if (quitting) return
        quitting = true
        main.hide()
        const sound = goodbye()
        if (sound !== "") {
            play(sound)
            quitTimer.start()
        } else Qt.quit()
    }
    function goodbye() { return state === "ready" ? eventSound("signOut") : "" }
    // it ends when the sound has played out; this only in case the sound never finishes
    readonly property Timer quitTimer: Timer { interval: 6000; onTriggered: Qt.quit() }
    function stepConversation(step) {
        const list = conversations.filter(c => !isCleared(c))
        if (!list.length) return
        const at = list.findIndex(c => c.id === openChannel)
        open(list[(at + step + list.length) % list.length].id)
    }
    // the message being answered or changed in the open conversation (one at a time)
    property var replying: null
    property var editing: null

    // --- emoticons: Skype 6's set (Emoticons.plist) and Skymu's reading of Unicode emoji
    readonly property var emoticons: JSON.parse(core.readText("assets/emoticons.json"))
    // what a shortcut or emoji reads as: text -> emoticon id
    readonly property var emoticonLookup: {
        const lookup = {}
        for (const emoticon of emoticons.set)
            for (const shortcut of emoticon.shortcuts) lookup[shortcut] = emoticon.id
        for (const text in emoticons.unicode) lookup[text] = emoticons.unicode[text]
        return lookup
    }
    // a Skype emoticon's Unicode emoji (for reactions, which Discord keeps as emoji)
    readonly property var emoticonEmoji: {
        const map = {}
        for (const text in emoticons.unicode) {
            const id = emoticons.unicode[text]
            if (!(id in map) && !text.endsWith("\ufe0f")) map[id] = text
        }
        return map
    }
    // longest first, so ":-)" is read before ":)"
    readonly property var emoticonPattern: new RegExp(Object.keys(emoticonLookup)
        .sort((a, b) => b.length - a.length)
        .map(text => text.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|"), "g")
    // starred conversations (Favorites), kept between runs
    property var favorites: []
    readonly property Settings kept: Settings {
        category: "dialtone"
        property string favorites: "[]"
    }
    Component.onCompleted: {
        // not to be signed in by itself: the core forgets the session before it is asked to restore it
        if (!prefs.autoSignIn) core.send({ cmd: "logout" })
        try { favorites = JSON.parse(kept.favorites) } catch (error) { favorites = [] }
        try { lists = JSON.parse(prefs.contactLists) } catch (error) { lists = [] }
        try { eventChanges = JSON.parse(prefs.eventSettings) } catch (error) { eventChanges = {} }
        try { notifyRules = JSON.parse(prefs.notifyRules) } catch (error) { notifyRules = {} }
        try { cleared = JSON.parse(prefs.clearedRecent) } catch (error) { cleared = {} }
    }
    // (and as it ends, so nothing is left behind until then)
    Component.onDestruction: if (!prefs.autoSignIn) core.send({ cmd: "logout" })
    // Preferences › Notifications, kept between runs
    readonly property Settings prefs: Settings {
        category: "notifications"
        property bool notifyVisual: true
        property string notifyUsing: "builtin"      // or "center"
        property string notifyPosition: "topRight"  // or "topLeft", "bottomLeft", "bottomRight"
        property bool stopWhileSharing: true        // no pop-ups while your screen is shared
        property bool soundCalls: true
        property bool soundMessages: true
        property bool soundAvailability: false
        // Details: what each event does where it differs from `events`, as JSON {id: {sound, play, ...}}
        property string eventSettings: "{}"
        // the user's own contact lists, as JSON [{name, members: [user id]}]
        property string contactLists: "[]"
        // when moods were seen to change, as JSON {user id: [the mood's MD5, ms]}: Discord doesn't tell
        property string moodTimes: "{}"
        // Messaging: emoticons drawn as pictures, members' names in their role's colour
        property bool showEmoticons: true
        property bool animateEmoticons: true
        property bool roleColors: true
        property bool sendWithEnter: true
        property bool contactsGrid: true
        property string contactsSort: "name"        // the list's column, "-" before it: reversed
        // General
        property bool autoSignIn: true              // the sign-in window's check box
        property bool keepInMenuBar: true
        property bool showInMenuBar: true
        property bool openHomeOnStart: false
        property bool skypeName: false              // the windows and menus say "Skype"
        // Calls
        property bool autoAnswer: false
        property bool incomingPanel: true
        property bool ringback: true
        property bool miniCall: true                // the small call panel while Skype is in the background
        // Messaging
        property bool inlineImages: true
        property int chatTextSize: 13               // View › Make Text Bigger, one of textSizes
        // Conversations: Notification Settings and what Clear Recent hid, as JSON by channel
        property string notifyRules: "{}"
        property string clearedRecent: "{}"
        // Audio/Video: the devices chosen ("" the system's own), levels, voice processing
        property string audioInput: ""
        property string audioOutput: ""
        property int inputPercent: 100
        property int outputPercent: 100
        property string voiceProfile: "VoiceIsolation"
        property string userVolumes: "{}"           // people's own volumes in calls: id -> [percent, muted]
        property string cameraDevice: ""
        // Privacy (Discord's own settings go through the core)
        property bool sendTyping: true
        property bool sendReadReceipts: true
    }
    // --- Notifications › Details: the events (Skype's, those that happen here), their sounds,
    // the words spoken; "theirs" what others do (Do Not Disturb silences it); "visual" where a built-in notification can show it
    readonly property var events: [
        { id: "signIn", title: "When I Sign In", sound: "Login", says: "You have signed in." },
        { id: "signOut", title: "When I Sign Out", sound: "Logout", says: "You have signed out." },
        "-",
        { id: "available", theirs: true, title: "Contact Becomes Available", sound: "Contact Available", kind: "soundAvailability", says: "@ is available.", visual: false },
        { id: "unavailable", theirs: true, title: "Contact Becomes Unavailable", sound: "Contact Unavailable", kind: "soundAvailability", says: "@ is unavailable.", visual: false },
        "-",
        { id: "incomingCall", theirs: true, title: "Incoming Call", sound: "Incoming Call", kind: "soundCalls", says: "Call from @.", repeats: true },
        { id: "callWaiting", theirs: true, title: "Incoming Call – Call Waiting", sound: "Call Waiting", kind: "soundCalls", says: "Call from @.", repeats: true },
        { id: "connecting", title: "Call Connecting", sound: "Touch Tone Dial Up", kind: "soundCalls", says: "Connecting." },
        { id: "outgoingCall", title: "Outgoing Call", sound: "Outgoing Call", kind: "soundCalls", says: "Calling @.", repeats: true },
        { id: "hangUp", title: "Hang Up", sound: "Hangup", kind: "soundCalls", says: "Call ended." },
        { id: "remoteHangUp", title: "Remote Party Hung Up", sound: "Remote Hangup", kind: "soundCalls", says: "@ has hung up." },
        { id: "holdCall", title: "Hold Call", sound: "Hold Call", kind: "soundCalls", says: "Hold call." },
        { id: "resumeCall", title: "Resume Call", sound: "Resume Call", kind: "soundCalls", says: "Resume call." },
        "-",
        { id: "firstMessage", theirs: true, title: "First Message Received", sound: "First Message Received", kind: "soundMessages", says: "Message from @.", visual: true },
        { id: "message", theirs: true, title: "Message Received", sound: "Message Received", kind: "soundMessages", says: "Message from @.", visual: true },
        { id: "messageSent", title: "Message Sent", sound: "Message Sent", kind: "soundMessages", says: "Message sent." },
        "-",
        { id: "request", theirs: true, title: "Contact Request Received", sound: "Authorisation Request Received", says: "Contact request from @.", visual: true },
        "-",
        { id: "fileIncoming", theirs: true, title: "Incoming File Transfer", sound: "Incoming File Transfer", kind: "soundMessages", says: "@ has sent a file.", visual: true },
        { id: "fileDone", title: "File Transfer Completed", sound: "File Transfer Complete", says: "File sent." },
        { id: "fileFailed", title: "File Transfer Failed", sound: "File Transfer Failed", says: "The file was not sent." }
    ]
    property var eventChanges: ({})
    // an event as it stands: {id, title, play, sound, repeat, bounce, bounceRepeat, speak, says, visual}
    function eventState(id) {
        const plain = events.find(e => e.id === id)
        const state = Object.assign({ play: true, repeat: !!plain.repeats, bounce: false, bounceRepeat: false, speak: false, visual: false },
                             plain, { showable: plain.visual !== undefined, group: plain.kind ?? "" }, eventChanges[id] ?? {})
        // (Overview turns whole kinds off)
        if (plain.kind && !prefs[plain.kind]) state.play = false
        return state
    }
    function changeEvent(id, change) {
        const next = Object.assign({}, eventChanges)
        // one sound turned on in a kind that was off: that one alone
        const kind = events.find(e => e.id === id).kind
        if (change.play && kind && !prefs[kind]) {
            for (const e of events) if (e.kind === kind) next[e.id] = Object.assign({}, next[e.id] ?? {}, { play: false })
            prefs[kind] = true
        }
        next[id] = Object.assign({}, next[id] ?? {}, change)
        eventChanges = next
        prefs.eventSettings = JSON.stringify(next)
    }
    // Overview's check box for a kind of sound: on, off, or only some of its events ("–")
    function soundsOf(kind) {
        const on = events.filter(e => e.kind === kind && eventState(e.id).play).length
        return !on ? Qt.Unchecked : on === events.filter(e => e.kind === kind).length ? Qt.Checked : Qt.PartiallyChecked
    }
    function setSounds(kind, on) {
        prefs[kind] = on
        if (on) for (const e of events) if (e.kind === kind && !eventState(e.id).play) changeEvent(e.id, { play: true })
    }
    // the sound an event makes now, "" for none
    function eventSound(id) {
        const e = eventState(id)
        return e.play ? e.sound : ""
    }
    // an event happens: its sound (unless it rings), the Dock's icon, the words
    function happened(id, who, quiet) {
        const e = eventState(id)
        if (doNotDisturb && e.theirs) return
        const sound = eventSound(id)
        if (sound !== "" && !quiet) play(sound)
        if (e.bounce && !main.active) main.alert(e.bounceRepeat ? 0 : 3000)
        if (e.speak && typeof core.speak === "function") core.speak(e.says.replace("@", who ?? ""))
    }
    // contacts signing in and out; not the crowd that comes with signing in or reconnecting
    property double readySince: 0
    function contactsTurned(before, after) {
        if (state !== "ready" || Date.now() - readySince < 15000) return
        const turned = friends.filter(f => ((before[f.id] ?? "offline") === "offline") !== ((after[f.id] ?? "offline") === "offline"))
        if (!turned.length || turned.length > 3) return
        for (const friend of turned) {
            const id = (after[friend.id] ?? "offline") === "offline" ? "unavailable" : "available"
            happened(id, friend.name, friend !== turned[0])
            if (eventState(id).visual) showNews(friend, id === "available" ? "came online" : "went offline", directWith(friend.id))
        }
    }
    // a built-in notification (or the Notification Center's) about someone
    function showNews(user, text, channel) {
        if (!prefs.notifyVisual || noPopups) return
        if (prefs.notifyUsing === "center") { core.notify(user.name, text, app.appIcon); return }
        notification.corner = prefs.notifyPosition
        notification.show({ channel: channel ?? "", name: user.name, text: text, avatar: user.avatar })
    }

    // --- the user's own contact lists
    property var lists: []
    function keepLists(next) { lists = next; prefs.contactLists = JSON.stringify(next) }
    function addList(name, members) { keepLists(lists.concat([{ name: name, members: members ?? [] }])) }
    function renameList(index, name) { keepLists(lists.map((l, i) => i === index ? { name: name, members: l.members } : l)) }
    function removeList(index) { keepLists(lists.filter((l, i) => i !== index)) }
    function toggleInList(index, user) {
        keepLists(lists.map((l, i) => i !== index ? l
            : { name: l.name, members: l.members.includes(user) ? l.members.filter(m => m !== user) : l.members.concat([user]) }))
    }

    // --- what Skype's menus do (AppMenuBar)
    // what the running core can do that earlier ones couldn't: "unread", "rename_contact", "rename_group",
    // "block", "remove_friend", "pins", "leave_server"; the menu items that need them show only then
    property var features: []
    // asked of the main window: its sheets
    signal confirmAsked(string label, string detail, string okText, var done)
    signal textAsked(string label, string text, string okText, var done)
    signal sheetAsked(string name)
    signal searchAsked()
    // the small windows (Find, Edit Mood Message, Contacts Monitor), made when first opened
    property var windows: ({})
    function openWindow(name) {
        if (!windows[name]) windows[name] = Qt.createComponent(name + ".qml").createObject(app, { store: app })
        windows[name].show()
        windows[name].raise()
        windows[name].requestActivate()
    }
    // the core is asked for something that may fail: then it is told (action_failed)
    property bool actionAsked: false
    function act(command) { actionAsked = true; core.send(command) }

    // File: a conversation nobody is in yet (reference/19): "Untitled", until people are added
    readonly property string draftId: "draft"
    property bool drafting: false
    function newConversation() {
        drafting = true
        open(draftId)
        showMain()
        Qt.callLater(addPeopleAsked)
    }

    // View: the chat's text, in Safari's steps of a fifth
    readonly property var textSizes: [9, 11, 13, 15, 18, 22]
    function stepTextSize(step) {
        const at = Math.max(0, textSizes.indexOf(prefs.chatTextSize)) + step
        if (at >= 0 && at < textSizes.length) prefs.chatTextSize = textSizes[at]
    }

    // Edit › Find, in the open conversation's loaded messages; step 1 is the next one, -1 the one before
    property string findText: ""
    property string findSaid: ""
    signal findAsked(string text, int step)
    signal selectionAsked(bool jump)        // scrolled to, or taken as the words to find
    function find(step) {
        if (findText === "") { openWindow("FindWindow"); return }
        findSaid = page === "conversation" && conversation(openChannel) ? "" : "Nowhere to search"
        if (findSaid === "") findAsked(findText, step)
    }

    // Conversations: the speakers' volume, as in Preferences › Audio/Video
    function changeVolume(by) {
        prefs.outputPercent = Math.max(0, Math.min(200, prefs.outputPercent + by))
        applyAudio()
    }
    // Notification Settings: channel -> {when: "all" | "mentions" | "none", words, read}
    property var notifyRules: ({})
    function isPrivate(channel) {
        return conversations.some(c => c.id === channel) || channel === echoId || channel.startsWith("sms") || channel.startsWith("tel:")
    }
    // (on a server only what names you, unless set otherwise)
    function notificationsFor(channel) { return notifyRules[channel]?.when ?? (isPrivate(channel) ? "all" : "mentions") }
    function setNotifyRule(channel, rule) {
        notifyRules = Object.assign({}, notifyRules, { [channel]: rule })
        prefs.notifyRules = JSON.stringify(notifyRules)
    }
    function wantsNews(message) {
        const when = notificationsFor(message.channel)
        if (when !== "mentions") return when === "all"
        // (on a server the core knows better: your roles, and "suppress @everyone")
        if (message.named ?? (!!me && (message.mentions ?? []).includes(me.id) || message.mention_everyone === true)) return true
        const words = (notifyRules[message.channel]?.words ?? "").toLowerCase().split(/\s+/).filter(w => w !== "")
        const said = words.length ? (message.text ?? "").toLowerCase().split(/[\s.,;:!?()\[\]{}"'“”«»*_~`|<>\/\\-]+/) : []
        return words.some(w => said.includes(w))
    }
    // Clear Recent: hidden from the sidebar (never on Discord) until opened or written in again
    property var cleared: ({})
    function isCleared(conversation) { return cleared[conversation.id] >= (conversation.last_time ?? 0) && !unread[conversation.id] }
    function keepCleared(next) { cleared = next; prefs.clearedRecent = JSON.stringify(next) }
    function clearRecent() {
        const next = Object.assign({}, cleared)
        for (const c of conversations) if (!isFavorite(c.id) && !unread[c.id]) next[c.id] = Date.now()
        keepCleared(next)
        if (page === "conversation" && openChannel in next) page = "contacts"
    }
    function askClearRecent() {
        confirmAsked("Clear all recent conversations?", "Clearing recent conversations removes them from the sidebar, but keeps their message history. "
                     + "They stay in History, and come back when opened or when someone writes.", "Clear Recent", clearRecent)
    }
    function recall(channel) {
        if (!(channel in cleared)) return
        const next = Object.assign({}, cleared)
        delete next[channel]
        keepCleared(next)
    }
    // Mark as Unread: the open conversation keeps its count until it's opened again
    property string keptUnread: ""
    function markUnread(channel) {
        const said = (messages[channel] ?? []).filter(m => /^[0-9]+$/.test(String(m.id)))
        const last = said.filter(m => m.author.id !== me?.id).pop() ?? said.pop()
        const id = last?.id ?? conversation(channel)?.last_message
        if (!id) return
        keptUnread = channel
        act({ cmd: "unread", channel: channel, message: id })
    }
    // the conversations, not the servers; a few a second, so that the core's queue takes them all
    readonly property var unreadConversations: conversations.filter(c => unread[c.id] || discordUnread[c.id]).map(c => c.id)
    function readNow(channel) {
        if (keptUnread === channel) keptUnread = ""
        const next = Object.assign({}, unread)
        delete next[channel]
        unread = next
        markRead(channel, true)
    }
    property var toRead: []
    function markAllRead() { toRead = unreadConversations; unread = ({}); keptUnread = ""; readTimer.start() }
    readonly property Timer readTimer: Timer {
        interval: 200; repeat: true; triggeredOnStart: true
        onTriggered: {
            if (!app.toRead.length) { stop(); return }
            app.markRead(app.toRead[0], true)
            app.toRead = app.toRead.slice(1)
        }
    }

    // Contacts: who its items are about: the open conversation's person, or the profile's
    readonly property var subject: {
        const c = page === "conversation" ? conversation(openChannel) : null
        const id = page === "profile" ? profileUser : c && c.kind === "direct" && !c.echo && !c.sms ? (c.recipients[0]?.id ?? "") : ""
        return id !== "" && id !== me?.id ? person(id) : null
    }
    property var blocked: []            // the people you blocked, as the core tells them
    function isBlocked(user) { return blocked.some(b => b.id === user) }
    function isFriend(user) { return friends.some(f => f.id === user) }
    function block(user, on) { act({ cmd: "block", user: user, blocked: on }) }
    function askBlock(user) {
        confirmAsked("Are you sure you want to block " + user.name + "?",
                     user.name + " will be blocked in your contacts and won’t be able to contact you.", "Block", () => block(user.id, true))
    }
    function askRemove(user) {
        confirmAsked("Are you sure you want to remove " + user.name + " from your contacts?",
                     "This will permanently remove " + user.name + " from your contacts.", "Remove", () => act({ cmd: "remove_friend", user: user.id }))
    }
    function askLeave(conversation) {
        confirmAsked("Are you sure you want to leave “" + title(conversation) + "”?", "This action cannot be undone.", "Leave",
                     () => core.send({ cmd: "leave_group", channel: conversation.id }))
    }
    function askRename(user) {
        textAsked("Rename “" + user.name + "”:", user.name, "Rename",
                  name => act({ cmd: "rename_contact", user: user.id, name: name === (user.realName ?? user.name) ? "" : name }))
    }
    function askRenameGroup(conversation) {
        textAsked("Rename “" + title(conversation) + "”:", title(conversation), "Rename",
                  // (left as it is: a group without a name shows its people's, and Discord tells everyone of a new one)
                  name => { if (name !== title(conversation)) act({ cmd: "rename_group", channel: conversation.id, name: name }) })
    }
    // the names you gave your contacts, user id -> name: shown everywhere but on servers, as Discord does
    property var nicknames: ({})
    function renamed(user) {
        const real = user.realName ?? user.name, name = nicknames[user.id] ?? real
        return name === user.name ? user : Object.assign({}, user, { name: name, realName: real })
    }
    function renamedIn(list) {
        return list.map(c => c.recipients.some(r => renamed(r) !== r) ? Object.assign({}, c, { recipients: c.recipients.map(r => renamed(r)) }) : c)
    }
    function takeNames(names) {
        if (JSON.stringify(names) === JSON.stringify(nicknames)) return
        nicknames = names
        conversations = renamedIn(conversations)
        for (const channel in messages) {
            if (serverChannels[channel]) continue
            for (const m of messages[channel]) if (m.author) m.author = renamed(m.author)
            messageChanged(channel, "")
        }
        messagesRevision++
    }

    // --- one person, from their menus
    function directWith(user) {
        if (user === echoId) return echoId
        return conversations.find(c => c.kind === "direct" && c.recipients[0]?.id === user)?.id ?? ""
    }
    // their conversation; one never had yet is made by the core, which then says "open"
    function messagePerson(user) {
        const channel = directWith(user)
        if (channel !== "") open(channel)
        else core.send({ cmd: "open_dm", user: user })
    }
    // a call with your camera on once it connects
    property bool cameraWanted: false
    function startVideoCall(channel) {
        if (activeCall) return
        cameraWanted = channel !== echoId
        startCall(channel)
    }
    function personEntries(user) {
        const channel = directWith(user.id)
        const known = user.id === echoId || user.id === me?.id || friends.some(f => f.id === user.id)
        return [
            { text: "Call", enabled: channel !== "" && !activeCall, action: () => startCall(channel) },
            { text: "Video Call", enabled: channel !== "" && channel !== echoId && !activeCall, action: () => startVideoCall(channel) },
            { text: "Instant Message", enabled: user.id !== me?.id, action: () => messagePerson(user.id) },
            "-",
            { text: "Show Profile", enabled: user.id !== echoId, action: () => showProfile(user.id) },
            { text: "Add to Contacts", visible: !known && !!user.username, action: () => addFriend(user.username) }
        ]
    }

    // what the windows and menus call the program: its own name, or (the user's choice, on their
    // own computer) the name of the app it looks like, with its icon, also on the launcher (so
    // in the Dock). Files and settings keep Dialtone's.
    // (a package can be made with that name for good)
    readonly property bool skypeNamed: prefs.skypeName || (typeof skypeBuild !== "undefined" && skypeBuild)
    readonly property string appName: skypeNamed ? "Skype" : "Dialtone"
    readonly property string appIcon: projectUrl.toString().replace("file://", "")
        + (skypeNamed ? "assets/icons/SkypeBlue_512x512.png" : "assets/extra/Dialtone.png")
    // (once both have changed)
    function showName() { core.showAs(appName, appIcon) }
    onAppNameChanged: Qt.callLater(showName)
    onAppIconChanged: Qt.callLater(showName)
    function showPreferences(pane) {
        preferences.pane = pane ?? "general"
        preferences.show()
        preferences.raise()
        preferences.requestActivate()
    }
    // --- calls, from dialtone-core's "call" reports
    // the call this device is in: {channel, phase, muted, deafened, participants, connected_ms, error}
    property var activeCall: null
    property string incomingChannel: ""
    // that call is from a conversation muted in Discord: shown, but it doesn't ring
    property bool incomingQuiet: false
    property var speaking: []
    // the call's pictures: "camera-<user>", "stream-<user>", "self-self" -> a file url that
    // changes with every new picture; and whether your screen is shared
    property var frames: ({})
    property bool callFullscreen: false
    property bool sharing: false
    property string shareStatus: ""
    function setCamera(on) { core.send({ cmd: "camera", on: on }) }
    function setSharing(on) { core.send({ cmd: "share", on: on }) }
    function watchStream(user) { core.send({ cmd: "watch", user: user }) }
    // calls going on, for CURRENT CALLS: [{call, channel, name, started}]
    readonly property var calls: activeCall ? [{ call: activeCall, channel: activeCall.channel,
        name: title(conversation(activeCall.channel)), started: callStarted }] : []
    property double callStarted: 0

    // anyone known by id: the people of the conversations, friends and you
    function person(id) {
        if (id === echoId) return echo
        if (String(id).startsWith("tel:")) return { id: id, name: smsName(String(id).slice(4)), avatar: null }
        if (profileData && profileData.user && profileData.user.id === id) return renamed(profileData.user)
        const member = (members?.rows ?? []).find(r => r.user && r.user.id === id)
        if (member) return member.user
        if (me && me.id === id) return me
        for (const c of conversations) for (const r of c.recipients) if (r.id === id) return r
        const friend = friends.find(f => f.id === id)
        if (friend) return friend
        // someone who only wrote in the open channel
        const said = (messages[openChannel] ?? []).find(m => m.author?.id === id)
        return said ? said.author : { id: id, name: "Someone", avatar: null }
    }
    function signOut() {
        if (activeCall) hangUp()
        core.send({ cmd: "logout" })
    }
    function startCall(channel) {
        if (activeCall) return
        if (channel === echoId) { startEcho(); return }
        if (channel.startsWith("sms:") || channel.startsWith("smsto:") || channel.startsWith("tel:")) {
            const c = conversation(channel)
            phone.dial(c.recipients[0].id.slice(4))
            return
        }
        core.send({ cmd: "call", channel: channel })
    }
    function hangUp() {
        if (echoPhase !== "") { endEcho(false); return }
        if (activeCall?.phone) { phone.hangUp(); return }
        core.send({ cmd: "hang_up" })
    }

    // --- the Echo / Sound Test Service: a call held here, not on Discord. Its greeting, then
    // 10 seconds of you recorded, its beep, the recording played back, its closing words.
    property string echoPhase: ""          // greeting, recording, beep, playback, outro
    property double echoLoudest: 0
    readonly property var echoCall: ({ channel: echoId, guild: null, phase: "Connected", muted: false, deafened: false,
                                       camera: false, error: null, participants: [{ user: echoId }] })
    function startEcho() {
        if (activeCall) return
        open(echoId)
        callReport({ incoming: incomingChannel, active: echoCall, speaking: [] })
        echoStep("greeting")
    }
    function echoStep(phase) {
        echoPhase = phase
        if (phase === "greeting") { echoVoice.source = assets + "sounds/Echo Greeting.ogg"; echoVoice.play() }
        else if (phase === "recording") core.echoRecord(10000)
        else if (phase === "beep") { echoVoice.source = assets + "sounds/Echo Beep.ogg"; echoVoice.play() }
        else if (phase === "playback") core.echoPlay()
        else if (phase === "outro") { echoVoice.source = assets + "sounds/Echo Outro.ogg"; echoVoice.play() }
    }
    function endEcho(finished) {
        echoPhase = ""
        echoVoice.stop()
        core.echoStop()
        callReport({ incoming: incomingChannel, active: null, speaking: [] })
        if (finished)
            echoSay(echoLoudest > 0.05 ? "Your microphone works: I heard you." : "I didn't hear anything. Check your microphone in Preferences › Audio/Video.")
    }
    readonly property MediaPlayer echoVoice: MediaPlayer {
        audioOutput: AudioOutput {}
        onMediaStatusChanged: {
            if (mediaStatus !== MediaPlayer.EndOfMedia) return
            if (app.echoPhase === "greeting") app.echoStep("recording")
            else if (app.echoPhase === "beep") app.echoStep("playback")
            else if (app.echoPhase === "outro") app.endEcho(true)
        }
        // Echo "speaks" while its voice plays
        onPlaybackStateChanged: if (app.echoPhase !== "")
            app.speaking = playbackState === MediaPlayer.PlayingState ? [app.echoId] : []
    }
    // the Dock's number: unread conversations' messages plus mentions of you on servers
    readonly property int badge: {
        let count = 0
        for (const id in unread) count += unread[id]
        for (const id in discordUnread) if (serverChannels[id]) count += discordUnread[id][2]
        return count
    }
    onBadgeChanged: core.setBadge(badge)
    // a second Skype started from the Dock: this one shows its window
    readonly property Connections activation: Connections {
        target: core
        function onActivateRequested() { app.showMain() }
    }
    readonly property Connections echoAudio: Connections {
        target: core
        function onEchoRecorded(loudest) { app.echoLoudest = loudest; app.echoStep("beep") }
        function onEchoPlayed() { app.speaking = []; app.echoStep("outro") }
        // you speaking into it: your own frame, and Echo's while it plays you back
        function onEchoLevel(level) {
            if (app.echoPhase === "recording") app.speaking = level > 0.08 ? [app.me?.id ?? ""] : []
        }
    }
    // the microphone, and everyone's sound. Deafened, you aren't heard either, and turning the
    // microphone on brings the sound back, as in Discord
    readonly property bool micOff: !!activeCall && (activeCall.muted || !!activeCall.deafened)
    function setMuted(muted) { core.send({ cmd: "mute", muted: muted, deafened: muted && !!activeCall?.deafened }) }
    function setDeafened(deafened) { core.send({ cmd: "mute", muted: !!activeCall?.muted, deafened: deafened }) }
    // Discord holds one call at a time, so a second one is answered by ending the first. The
    // core does that itself (once the first has let go of the devices) when it says "switches";
    // Echo's call and the phone's are the window's own to end
    property bool coreSwitches: false
    readonly property bool canAnswer: incomingChannel !== "" && (!activeCall || !!activeCall.phone || echoPhase !== "" || coreSwitches)
    // the call being answered while the first one ends: it rings no more
    property string answering: ""
    readonly property Timer answerTimer: Timer { interval: 13000; onTriggered: { app.answering = ""; app.showIncoming(); app.ringForCall() } }
    function answer() {
        const channel = incomingChannel
        if (!canAnswer) return
        answering = channel
        answerTimer.restart()
        if (activeCall && (activeCall.phone || echoPhase !== "")) hangUp()
        core.send({ cmd: "answer", channel: channel })
        showIncoming()
        ringForCall()
    }
    function decline() { core.send({ cmd: "decline" }) }

    // the ringing sounds: Skype's own, looped while they last
    readonly property Timer autoAnswer: Timer { interval: 2000; onTriggered: if (app.incomingChannel !== "") app.answer() }
    readonly property Timer echoTimer: Timer {
        property string text
        interval: 900
        onTriggered: app.echoSay(text)
    }
    property string ringing: ""
    readonly property MediaPlayer ring: MediaPlayer {
        loops: MediaPlayer.Infinite
        audioOutput: AudioOutput {}
    }
    function ringWith(name) {
        // "Incoming Call" and "Outgoing Call": as Notifications › Details has them
        const id = name === "Incoming Call" ? "incomingCall" : name === "Outgoing Call" ? "outgoingCall" : name === "Call Waiting" ? "callWaiting" : ""
        if (name !== ringing) {
            ringing = name
            if (id !== "") happened(id, id !== "outgoingCall" ? (incoming.call?.name ?? callerOf(incomingChannel)?.name) : title(conversation(activeCall?.channel ?? "")), true)
        }
        const chosen = id !== "" ? eventSound(id) : ""
        ring.loops = id !== "" && eventState(id).repeat ? MediaPlayer.Infinite : 1
        const source = chosen !== "" ? assets + "sounds/" + chosen + ".ogg" : ""
        if (ring.source.toString() === source) return
        ring.stop()
        ring.source = source
        if (source !== "") ring.play()
    }
    // the dialling tones are heard out before the ring (they last this long; silence follows them)
    readonly property Timer dialTones: Timer { interval: 1300; onTriggered: app.ringForCall() }
    // what rings: an incoming call, or another one while you are in one; or our call, for as
    // long as Discord rings the people called
    function showIncoming() {
        // (a call on the phone keeps its panel)
        if (incomingChannel === "" && incoming.call?.phone) return
        incoming.call = canAnswer && incomingChannel !== answering && prefs.incomingPanel && !doNotDisturb ? callerOf(incomingChannel) : null
    }
    function ringForCall() {
        if (incoming.call?.phone && incomingChannel === "") return
        if (incomingChannel !== "" && incomingChannel !== answering && !doNotDisturb && !incomingQuiet) ringWith(activeCall ? "Call Waiting" : "Incoming Call")
        else if (activeCall?.ringing && waitingForOthers(activeCall) && prefs.ringback) {
            if (!dialTones.running) ringWith("Outgoing Call")
        } else ringWith("")
    }
    function callReport(event) {
        incomingQuiet = event.incoming_quiet === true
        // Discord's reports don't end the Echo call or the phone's
        if ((echoPhase !== "" && event.active !== echoCall || phoneCallOn && !(event.active?.phone)) && !event.active) {
            incomingChannel = event.incoming ?? ""
            coreSwitches = event.switches ?? coreSwitches
            showIncoming()
            ringForCall()
            return
        }
        const answered = !!event.active && [incomingChannel, answering].includes(event.active.channel)
        // one call straight after another: the first ends, then the second begins (moved to
        // another voice channel of the same server, it's one call that goes on)
        if (activeCall && event.active && activeCall.channel !== event.active.channel
            && !(event.active.guild && activeCall.guild === event.active.guild))
            callReport({ incoming: null, active: null, speaking: [] })
        const before = activeCall
        incomingChannel = event.incoming ?? ""
        speaking = event.speaking ?? []
        sharing = event.sharing ?? false
        shareStatus = event.share_status ?? ""
        coreSwitches = event.switches ?? coreSwitches
        if (event.active?.channel === answering || answering !== incomingChannel) { answering = ""; answerTimer.stop() }
        activeCall = event.active ?? null
        if (activeCall && !before) {
            callStarted = Date.now()
            open(activeCall.channel)
            page = "call"
        }
        // the time counts from when someone else is there (an answered call), not from ringing
        if (activeCall && !waitingForOthers(activeCall) && (!before || waitingForOthers(before)))
            callStarted = Date.now()
        // testing: the call shown above its conversation once it's answered
        if (shotWindow === "callcompact" && activeCall && !waitingForOthers(activeCall)) page = "conversation"
        if (!activeCall && before) {
            frames = ({})
            callFullscreen = false
            // (the last one there having left first, that was already heard)
            happened("hangUp")
            cameraWanted = false
            // the call's end, in the conversation and so in History (Discord keeps no length)
            if (callStarted && !waitingForOthers(before)) {
                addMessage({ id: "local-call-" + Date.now(), channel: before.channel, author: me ?? person(""),
                             text: "", time: Date.now(), kind: -1, localKind: "callEnded",
                             seconds: Math.round((Date.now() - callStarted) / 1000), attachments: [] }, false)
            }
            callStarted = 0
            if (page === "call") page = "conversation"
        }
        if (activeCall && !before && !activeCall.phone && !answered && waitingForOthers(activeCall)) {
            happened("connecting")
            if (eventSound("connecting") !== "") dialTones.restart()
        }
        if (!activeCall) dialTones.stop()
        if (activeCall?.phase === "Connected" && cameraWanted) { cameraWanted = false; setCamera(true) }
        // someone gone from a call that goes on: they hung up, in a group too (a call that failed
        // loses everyone at once, that isn't them leaving)
        const goesOn = !!before && !!activeCall && before.channel === activeCall.channel && !activeCall.phone
            && activeCall.phase !== "Failed" && !activeCall.error
        const gone = goesOn ? before.participants.filter(p => p.user !== me?.id && !activeCall.participants.some(q => q.user === p.user)) : []
        if (gone.length) happened("remoteHangUp", person(gone[0].user).name)
        showIncoming()
        ringForCall()
        // Preferences › Calls: answered on its own after a moment
        if (incomingChannel !== "" && answering === "" && !activeCall && prefs.autoAnswer && !doNotDisturb && !incomingQuiet) autoAnswer.restart()
        else autoAnswer.stop()
    }
    // our call, before anyone else has joined it (a server's voice channel doesn't ring)
    // (no call: the moment one ends, before callStarted is cleared, bindings still ask)
    function waitingForOthers(call) {
        if (!call || call.guild || call.phase === "Failed" || call.error) return false
        return !call.participants.some(p => !me || p.user !== me.id)
    }
    function callerOf(channel) {
        const c = conversation(channel)
        const who = c && c.kind === "direct" ? c.recipients[0] : null
        return { call: channel, channel: channel, name: title(c), avatar: who ? who.avatar : (c?.server?.icon ?? null) }
    }

    // a message from someone else, while Skype is behind or the conversation not open
    function notifyMessage(message) {
        if (!prefs.notifyVisual || noPopups) return
        if (onScreen === message.channel) return
        const conversation = conversations.find(c => c.id === message.channel)
        const place = serverChannels[message.channel]
        const name = conversation && conversation.kind === "group" ? message.author.name + " in " + title(conversation)
            : place ? message.author.name + " in " + (place.parent ? "" : "#") + place.channel.name : message.author.name
        const text = wordsOf(message.text) || message.system
            || ((message.attachments ?? []).length ? "Sent a file" : (message.stickers ?? []).length ? "Sent a sticker" : "Sent a message")
        if (prefs.notifyUsing === "center") {
            core.notify(name, text, app.appIcon)
        } else {
            notification.corner = prefs.notifyPosition
            notification.show({ channel: message.channel, name: name, text: text, avatar: message.author.avatar })
        }
    }
    function isFavorite(channel) { return favorites.includes(channel) }
    function toggleFavorite(channel) {
        favorites = isFavorite(channel) ? favorites.filter(c => c !== channel) : favorites.concat([channel])
        kept.favorites = JSON.stringify(favorites)
    }

    signal messageAdded(string channel, var message)
    signal messageChanged(string channel, string id)
    signal historyLoaded(string channel, bool older)

    readonly property url assets: projectUrl + "assets/"
    function image(name) { return assets + "images/" + name + ".png" }
    // pictures Skype didn't have, drawn in its style (tools/make-glyphs.py)
    function extra(name) { return assets + "extra/" + name + ".png" }

    // --- the phone, through KDE Connect: its text messages as conversations "sms:<thread>",
    // calls dialled on it, its incoming calls shown here
    property var smsThreads: ({})       // thread -> {thread, address, last, date}
    readonly property var smsList: Object.values(smsThreads).sort((a, b) => b.date - a.date)
    function smsName(address) { return phone.nameOf(address) || address }
    function smsMessage(m) {
        return { id: "sms-" + m.id, channel: "sms:" + m.thread, text: m.body, time: m.date, kind: 0, attachments: [],
                 author: m.sent ? (me ?? person("")) : { id: "tel:" + m.address, name: smsName(m.address), avatar: null } }
    }
    readonly property Connections phoneEvents: Connections {
        target: phone
        function onDeviceChanged() { if (phone.device.id) phone.loadThreads() }
        function onMessage(m) {
            const known = app.smsThreads[m.thread]
            if (!known || m.date >= known.date) {
                const next = Object.assign({}, app.smsThreads)
                next[m.thread] = { thread: m.thread, address: m.address || known?.address || "", last: m.body, date: m.date }
                app.smsThreads = next
            }
            const channel = "sms:" + m.thread
            if (channel in app.messages) {
                const list = app.messages[channel]
                if (!list.some(x => x.id === "sms-" + m.id)) {
                    list.push(app.smsMessage(m))
                    list.sort((a, b) => a.time - b.time)
                    app.messages[channel] = list
                    app.messagesRevision++
                    app.messageChanged(channel, "")
                }
            }
            // a new one from someone, just now: as a message would ring
            if (!m.sent && !m.read && Date.now() - m.date < 60000) {
                app.happened("message", app.smsMessage(m).author.name)
                app.notifyMessage(app.smsMessage(m))
            }
        }
        function onCall(event, number, name) {
            const who = name || app.smsName(number) || number || "Unknown number"
            // KDE Connect calls a ringing phone "callReceived" (older versions: "ringing")
            const ringing = event === "callReceived" || event === "ringing"
            // over Bluetooth the call shows itself, and can be answered: KDE Connect only adds noise
            if (phone.bluetooth) return
            if (ringing) {
                if (app.doNotDisturb) return
                app.ringWith("Incoming Call")
                incoming.call = { phone: true, number: number, name: who + "  (phone)", avatar: null }
            } else {
                if (incoming.call?.phone && !incoming.call?.bluetooth) { incoming.call = null; app.ringWith("") }
                if (event === "missedCall" && !app.noPopups) core.notify("Missed call", who + " called your phone.", "")
            }
        }
    }
    // the phone's call over Bluetooth, shown as a Skype call: "tel:<number>"
    property bool phoneCallOn: false
    property var lastPhoneCall: ({})
    function phoneCallObject(c) {
        const active = c.state === "active" || c.state === "held"
        return { channel: "tel:" + (c.number || "unknown"), guild: null, phone: true, held: c.state === "held", muted: false, deafened: false, camera: false,
                 phase: active ? "Connected" : "Waiting", error: null,
                 participants: active ? [{ user: "tel:" + (c.number || "unknown") }] : [] }
    }
    // testing (DIALTONE_SHOT_WINDOW=bt): what the phone looks like from here
    readonly property Timer btCheck: Timer {
        running: shotWindow === "bt"; interval: 7000
        onTriggered: console.log("dialtone: bluetooth phone", phone.bluetooth, JSON.stringify(phone.btCall), "kde connect", JSON.stringify(phone.device), "sms threads", Object.keys(app.smsThreads).length, JSON.stringify(app.smsList.slice(0, 2).map(t => ({ a: t.address.slice(0, 4) + "…", n: app.smsName(t.address) !== t.address }))))
    }
    readonly property Connections bluetoothCalls: Connections {
        target: phone
        function onBtCallChanged() {
            const c = phone.btCall
            const state = c.state ?? ""
            // it rang and went without an answer: a missed call
            const before = app.lastPhoneCall
            app.lastPhoneCall = c
            if (before.state === "active" && state === "held") app.happened("holdCall")
            if (before.state === "held" && state === "active") app.happened("resumeCall")
            if (state === "" && (before.state === "incoming" || before.state === "waiting") && !app.noPopups)
                core.notify("Missed call", (before.name || before.number || "Someone") + " called your phone.", "")
            if (state === "incoming" || state === "waiting") {
                if (app.doNotDisturb) return
                app.ringWith("Incoming Call")
                incoming.call = { phone: true, bluetooth: true, number: c.number, name: (c.name || c.number || "Unknown number"), avatar: null }
                return
            }
            if (incoming.call?.bluetooth) { incoming.call = null; app.ringWith("") }
            if (state === "") {
                if (app.phoneCallOn) {
                    app.phoneCallOn = false
                    // (not a Discord call answered over it)
                    if (app.activeCall?.phone) app.callReport({ incoming: app.incomingChannel, active: null, speaking: [] })
                }
                return
            }
            // taken on the phone itself during a call here: that's the phone's business
            if (app.activeCall && !app.activeCall.phone) return
            // dialling, ringing at their end, talking, on hold
            app.phoneCallOn = true
            app.callReport({ incoming: app.incomingChannel, active: app.phoneCallObject(c), speaking: [] })
        }
    }
    // a number typed in the dial pad: its conversation (an existing thread, or a new one)
    function textNumber(number) {
        const digits = n => String(n).replace(/[^0-9]/g, "").slice(-9)
        const thread = smsList.find(t => digits(t.address) === digits(number) && digits(number) !== "")
        open(thread ? "sms:" + thread.thread : "smsto:" + number)
    }

    // Skype's Echo / Sound Test Service, here a stand-in until it can test sound
    readonly property string echoId: "echo123"
    readonly property var echo: ({ id: echoId, name: "Echo / Sound Test Service", username: "echo123",
                                   avatar: projectUrl + "assets/extra/EchoAvatar.png" })
    function echoSay(text) {
        addMessage({ id: "echo-" + Date.now() + Math.random(), channel: echoId, author: echo, text: text,
                     time: Date.now(), kind: 0, attachments: [] }, false)
    }

    // a direct or group conversation, or a server's channel as one ({kind: "channel", server, ...})
    function conversation(channel) {
        if (channel === draftId) return drafting ? { id: draftId, kind: "group", name: "Untitled", recipients: [], draft: true } : null
        if (channel === echoId) return { id: echoId, kind: "direct", name: echo.name, recipients: [echo], echo: true }
        if (channel.startsWith("tel:")) {
            const number = channel.slice(4)
            const name = smsName(number)
            return { id: channel, kind: "direct", sms: true, name: name, recipients: [{ id: channel, name: name, avatar: null }] }
        }
        if (channel.startsWith("sms:") || channel.startsWith("smsto:")) {
            const thread = smsThreads[channel.slice(4)]
            const address = channel.startsWith("smsto:") ? channel.slice(6) : (thread?.address ?? "")
            const name = smsName(address)
            return { id: channel, kind: "direct", sms: true, name: name, recipients: [{ id: "tel:" + address, name: name, avatar: null }] }
        }
        const found = conversations.find(c => c.id === channel)
        if (found) return found
        const place = serverChannels[channel]
        if (place) return { id: channel, kind: "channel", name: place.channel.name, channelKind: place.channel.kind,
                            server: place.server, parent: place.parent ?? null, count: place.channel.count ?? 0, recipients: [] }
        return null
    }
    function title(conversation) {
        if (!conversation) return ""
        if (conversation.kind === "channel") return (conversation.parent ? "" : "#") + conversation.name
        if (conversation.name) return conversation.name
        const names = conversation.recipients.map(user => user.name).join(", ")
        // a group nobody else is in any more: Skype's name for a group without one
        return names || "Untitled"
    }
    function presenceOf(user) { return user === echoId ? "online" : (presence[user] ?? "offline") }
    function statusOf(conversation) {
        if (conversation && conversation.sms) return "skypeout"
        if (conversation && conversation.echo) return "online"
        if (!conversation || conversation.kind !== "direct" || conversation.recipients.length === 0) return "group"
        return presence[conversation.recipients[0].id] ?? "offline"
    }
    function moodOf(conversation) {
        if (!conversation || conversation.kind !== "direct" || conversation.recipients.length === 0) return ""
        return moods[conversation.recipients[0].id] ?? ""
    }
    function presenceImage(status) {
        return image({ online: "PresenceOnline", idle: "PresenceAway", dnd: "PresenceDoNotDisturb",
                       group: "PresenceConference", skypeout: "PresenceSkypeOut" }[status] ?? "PresenceOffline")
    }

    function open(channel) {
        if (channel === draftId) messages[channel] = []
        openChannel = channel
        page = "conversation"
        if (channel !== draftId) drafting = false
        if (keptUnread === channel) keptUnread = ""
        recall(channel)
        if (channel.startsWith("sms:") && !(channel in messages)) {
            messages[channel] = []
            phone.loadThread(Number(channel.slice(4)))
        }
        if ((channel.startsWith("smsto:") || channel.startsWith("tel:")) && !(channel in messages)) messages[channel] = []
        if (channel === echoId && !(channel in messages)) {
            messages[channel] = []
            echoSay(("Hello, this is Echo, the " + appName + " sound test service. Call me to test your microphone and speakers."))
        }
        clearUnread(channel)
        // a forum has posts in place of messages
        if (isForum(channel)) {
            if (forum?.channel !== channel) forum = { channel: channel, posts: [], tags: [], loading: true, more: false, can_post: false, needs_tag: false, error: null }
            core.send({ cmd: "forum", channel: channel })
        } else if (!(channel in messages)) core.send({ cmd: "history", channel: channel })
        replying = null
        editing = null
        markRead(channel)
    }
    // the conversation you are looking at: on screen, the window in front. One left open behind
    // other windows counts what comes in, and is read when you are back at it
    readonly property string onScreen: main.active && page === "conversation" ? openChannel : ""
    onOnScreenChanged: if (onScreen !== "" && onScreen !== keptUnread) { clearUnread(onScreen); markRead(onScreen) }
    function clearUnread(channel) {
        if (!unread[channel]) return
        const next = Object.assign({}, unread)
        delete next[channel]
        unread = next
    }
    // Discord hears it's been read (so the phone's count goes too)
    // (asked for in the menu: also when it isn't to happen on its own)
    // the last message heard of in server channels not opened, where new ones are to be read at once
    property var newest: ({})
    function markRead(channel, asked) {
        if (!prefs.sendReadReceipts && !asked || channel === echoId) return
        const list = messages[channel] ?? []
        const last = list.length ? list[list.length - 1] : null
        const lastId = last && !last.pending && !last.localKind ? last.id : (conversation(channel)?.last_message ?? newest[channel] ?? "")
        if (lastId && discordUnread[channel]) core.send({ cmd: "read", channel: channel, message: lastId })
    }
    // older messages, asked when the chat is scrolled to its top
    // a search in a conversation's messages: {channel, query, total, hits, busy, error}
    property var search: null
    function searchMessages(query) {
        if (openChannel === "" || openChannel === echoId) return
        search = { channel: openChannel, query: query, total: 0, hits: [], busy: true, error: "" }
        // (the core's client takes one of the two at a time: the other is dropped without a word)
        if (pins?.busy) pins = Object.assign({}, pins, { busy: false, error: "Stopped by a search. Open them again." })
        page = "search"
        core.send({ cmd: "search", channel: openChannel, query: query })
    }
    // an invite being looked at: {code, name, about, icon, error, busy, joining}
    property var invite: null
    signal inviteAsked()
    function lookAtInvite(code) {
        invite = { code: code, busy: true }
        core.send({ cmd: "invite", code: code })
    }
    function joinInvite() {
        if (!invite) return
        invite = Object.assign({}, invite, { joining: true })
        core.send({ cmd: "join", code: invite.code })
    }
    function placeServers(list) {
        servers = list
        const places = {}
        for (const server of servers)
            for (const category of server.categories)
                for (const channel of category.channels)
                    places[channel.id] = { channel: channel, server: server }
        // a thread or a forum's post is a channel of its own, inside another
        for (const parent in threads) {
            const place = places[parent]
            if (place) for (const thread of threads[parent]) places[thread.id] = { channel: thread, server: place.server, parent: place.channel }
        }
        serverChannels = places
    }
    // the active threads of each channel, latest first: channel id -> [{id, name, joined, count, last_time}]
    property var threads: ({})
    function isForum(channel) { return [15, 16].includes(serverChannels[channel]?.channel.kind) }
    // the forum on screen: {channel, posts, tags, more, loading, can_post, needs_tag, error}
    property var forum: null
    // a thread or a post being made: {parent, error}; null when none is
    property var making: null
    function newThread(channel, name, message) {
        making = { parent: channel, error: "" }
        core.send({ cmd: "new_thread", channel: channel, name: name, message: message ?? null })
    }
    function newPost(channel, title, text, tags) {
        making = { parent: channel, error: "" }
        core.send({ cmd: "new_post", channel: channel, title: title, text: text, tags: tags })
    }
    property var olderAsked: ({})
    property var historyEnd: ({})
    function loadOlder(channel) {
        if (olderAsked[channel] || historyEnd[channel] || channel === echoId) return
        const oldest = (messages[channel] ?? []).find(m => !m.pending && !m.localKind && /^[0-9]+$/.test(String(m.id)))
        if (!oldest) return
        olderAsked = Object.assign({}, olderAsked, { [channel]: true })
        core.send({ cmd: "history", channel: channel, before: oldest.id })
    }
    function dropPending(channel, nonce) {
        const list = messages[channel]
        if (!list) return
        messages[channel] = list.filter(m => !(m.pending && m.nonce === nonce))
        messagesRevision++
        messageChanged(channel, "")
    }
    property bool awaitingGroup: false
    property string actionProblem: ""
    function addFriend(username) { core.send({ cmd: "add_friend", username: username }) }
    function answerRequest(user, accept) { core.send({ cmd: "friend_request", user: user, accept: accept }) }
    // your reaction on a message, put or taken back
    function react(message, emoji, custom, add) {
        core.send({ cmd: "react", channel: message.channel, message: message.id, emoji: emoji, custom: custom || undefined, add: add })
    }
    function applyReaction(channel, id, emoji, custom, user, add, clear) {
        const list = messages[channel]
        const message = list ? list.find(m => m.id === id) : null
        if (!message) return
        let reactions = (message.reactions ?? []).slice()
        const same = r => custom ? r.custom === custom : (!r.custom && r.emoji === emoji)
        if (clear) reactions = emoji || custom ? reactions.filter(r => !same(r)) : []
        else {
            const mine = !!me && user === me.id
            const at = reactions.findIndex(same)
            if (add) {
                if (at < 0) reactions.push({ emoji: emoji, custom: custom ?? null, count: 1, me: mine })
                else reactions[at] = Object.assign({}, reactions[at], { count: reactions[at].count + 1, me: reactions[at].me || mine })
            } else if (at >= 0) {
                const left = reactions[at].count - 1
                if (left <= 0) reactions.splice(at, 1)
                else reactions[at] = Object.assign({}, reactions[at], { count: left, me: mine ? false : reactions[at].me })
            }
        }
        message.reactions = reactions
        messagesRevision++
        messageChanged(channel, id)
    }
    function editMessage(message, text) {
        core.send({ cmd: "edit", channel: message.channel, message: message.id, text: text })
        editing = null
    }
    function deleteMessage(message) {
        core.send({ cmd: "delete", channel: message.channel, message: message.id })
    }
    // upload progress by nonce, 0..1
    property var uploads: ({})
    function sendFile(channel, path, caption) {
        const nonce = String(Date.now()) + String(Math.floor(Math.random() * 1000))
        const name = decodeURIComponent(String(path).replace(/^file:\/\//, "")).split("/").pop()
        addMessage({ id: "pending-" + nonce, channel: channel, author: me, text: caption ?? "", time: Date.now(), kind: 0,
                     pending: true, nonce: nonce, attachments: [{ filename: name, type: "", url: "" }] }, false)
        core.send({ cmd: "send_file", channel: channel, path: decodeURIComponent(String(path).replace(/^file:\/\//, "")),
                    text: caption ?? "", nonce: nonce })
        happened("messageSent")
        return nonce
    }
    // a picture from the clipboard: its file here (core.clipboardPicture) goes once it is sent
    property var pasted: ({})
    function sendPicture(channel, path, caption) { pasted[sendFile(channel, path, caption)] = path }
    function pictureSent(nonce) {
        if (!(nonce in pasted)) return
        core.dropPicture(pasted[nonce])
        delete pasted[nonce]
    }

    // --- stickers: {sets: [{name, guild, stickers}], anywhere}, once the emoticon menu asked for them
    property var stickers: null
    property bool stickersAsked: false
    function loadStickers() {
        if (stickersAsked && !stickers?.error) return
        stickersAsked = true
        core.send({ cmd: "stickers" })
    }
    // Discord's conversations and channels, not the phone's and not Echo
    function onDiscord(channel) { return /^[0-9]+$/.test(channel) }
    // the ones that may be sent there: without Nitro a server's own only on that server; and only
    // those with a picture (Discord's own drawings have none the window can show)
    function stickersFor(channel) {
        if (!stickers || !onDiscord(channel)) return []
        const place = serverChannels[channel]
        const elsewhere = stickers.anywhere === true && (place?.parent ?? place?.channel)?.other_stickers !== false
        return (stickers.sets ?? []).filter(s => !s.guild || s.guild === place?.server.id || elsewhere)
            .map(s => ({ name: s.name, guild: s.guild, stickers: s.stickers.filter(one => one.url) }))
            .filter(s => s.stickers.length)
            // this server's own first
            .sort((a, b) => (b.guild === place?.server.id) - (a.guild === place?.server.id))
    }
    function sendSticker(channel, sticker) {
        const nonce = String(Date.now()) + String(Math.floor(Math.random() * 1000))
        const reply = replying && replying.channel === channel ? replying.id : undefined
        core.send({ cmd: "send", channel: channel, text: "", sticker: sticker.id, nonce: nonce, reply: reply })
        replying = null
        happened("messageSent")
    }

    // --- pinned messages of a conversation: {channel, hits, more, busy, error}
    property var pins: null
    function hasPins(channel) { return features.includes("pins") && onDiscord(channel) && !isForum(channel) }
    // in a direct or group conversation anyone may; on a server it takes the permission
    function canPin(channel) {
        if (!hasPins(channel)) return false
        const place = serverChannels[channel]
        return !place || (place.parent ?? place.channel).can_pin === true
    }
    function isPinned(message) { return !!pins && pins.channel === message.channel && pins.hits.some(h => h.id === message.id) }
    function loadPins(channel, more) {
        pins = { channel: channel, hits: more && pins ? pins.hits : [], more: null, busy: true, error: "" }
        if (search?.busy) search = Object.assign({}, search, { busy: false, error: "Stopped. Search again." })
        core.send({ cmd: "pins", channel: channel, before: more })
    }
    function pin(message, on) { core.send({ cmd: "pin", channel: message.channel, message: message.id, pinned: on }) }

    // the server being left: with it goes its open channel
    property string leaving: ""
    function leaveServer(id) {
        leaving = id
        core.send({ cmd: "leave_server", server: id })
    }

    // the name a mention in a text stands for, with its sign ("@", "@!", "@&" a role's, "#")
    function mentionName(sign, id) {
        if (sign === "#") return serverChannels[id] ? "#" + serverChannels[id].channel.name : ""
        if (sign !== "@&") return "@" + person(id).name
        for (const server of servers) for (const role of server.roles ?? []) if (role[0] === id) return "@" + role[2]
        return "@role"
    }
    // a text's words alone, with names for its mentions
    function wordsOf(text) {
        return Mentions.read(Markdown.plain(text), (sign, id) => mentionName(sign, id) || "#channel").text.replace(/<a?:(\w+):\d+>/g, ":$1:")
    }

    // what was typed in a conversation and not sent, as Discord takes it: channel -> text. Kept
    // only while the program runs
    property var drafts: ({})
    function keepDraft(channel, text) { if (text.trim() !== "") drafts[channel] = text; else delete drafts[channel] }
    function takeDraft(channel) { const text = drafts[channel] ?? ""; delete drafts[channel]; return text }
    signal draftReturned(string channel)
    // messages on their way: nonce -> {channel, text}
    property var onTheWay: ({})

    function sendText(channel, text) {
        if (channel.startsWith("sms:") || channel.startsWith("smsto:") || channel.startsWith("tel:")) {
            // a number (a new conversation, or a call's): its thread if it has one, else a new SMS
            const number = channel.startsWith("smsto:") ? channel.slice(6) : channel.startsWith("tel:") ? channel.slice(4) : ""
            const digits = n => String(n).replace(/[^0-9]/g, "").slice(-9)
            const thread = number ? smsList.find(t => digits(t.address) === digits(number) && digits(number) !== "") : null
            if (channel.startsWith("sms:")) phone.reply(Number(channel.slice(4)), text)
            else if (thread) phone.reply(Number(thread.thread), text)
            else phone.sendSms(number, text)
            addMessage({ id: "sms-out-" + Date.now(), channel: channel, author: me, text: text, time: Date.now(), kind: 0, attachments: [] }, false)
            happened("messageSent")
            return
        }
        if (channel === echoId) {
            addMessage({ id: "echo-me-" + Date.now(), channel: channel, author: me, text: text, time: Date.now(), kind: 0, attachments: [] }, false)
            happened("messageSent")
            echoTimer.text = text
            echoTimer.restart()
            return
        }
        if (channel === draftId) return
        const nonce = String(Date.now()) + String(Math.floor(Math.random() * 1000))
        const reply = replying && replying.channel === channel ? replying.id : undefined
        onTheWay[nonce] = { channel: channel, text: text }
        core.send({ cmd: "send", channel: channel, text: text, nonce: nonce, reply: reply })
        replying = null
        happened("messageSent")
    }

    // something didn't work: heard unless its kind of sound is off
    function failed(kind) { if (prefs[kind]) play("Call Error 1") }
    // Skype's own sounds (.ogg copies of its .m4a)
    function play(name) {
        sound.source = assets + "sounds/" + name + ".ogg"
        sound.play()
    }
    function addMessage(message, notify) {
        // a server's channel keeps messages only once it has been opened (its history comes then)
        const direct = isPrivate(message.channel)
        if (direct) { message.author = renamed(message.author); recall(message.channel) }
        const theirs = !!me && message.author.id !== me.id
        // muted in Discord, sent silently, from someone blocked: "quiet", says the core. Nothing is
        // heard or shown, and what it counts for comes with the core's next "unread". (Notification
        // Settings made here for a server's channel say more than Discord's level for the server)
        const rule = notifyRules[message.channel]
        if (!direct && rule?.read) newest[message.channel] = message.id
        const asked = !direct && !!rule && (rule.when === "all" || rule.when === "mentions" && !!rule.words) && !isBlocked(message.author.id)
        const news = notify && theirs && (message.quiet !== true || asked)
        if (!direct && !(message.channel in messages)) {
            // a server's channel not opened yet: it may be news all the same
            if (news) messageNews(message)
            return
        }
        const list = messages[message.channel] ?? []
        if (list.some(m => m.id === message.id)) return
        // a sent message replaces its stand-in, found by nonce
        const pending = message.nonce ? list.findIndex(m => m.pending && m.nonce === message.nonce) : -1
        if (pending >= 0) pictureSent(message.nonce)
        if (pending >= 0) list[pending] = message
        else list.push(message)
        messages[message.channel] = list
        messagesRevision++
        messageAdded(message.channel, message)
        // the conversation moves to the top of Recent
        const index = conversations.findIndex(c => c.id === message.channel)
        if (index > 0) {
            const moved = conversations.slice()
            const [item] = moved.splice(index, 1)
            item.last_time = message.time
            moved.unshift(item)
            conversations = moved
        }
        // a count on the conversation in Recent until it is opened
        if (news && direct && !rule?.read && onScreen !== message.channel) {
            const next = Object.assign({}, unread)
            next[message.channel] = (next[message.channel] ?? 0) + 1
            unread = next
        }
        // (a call's own message comes as it rings: that is heard already)
        if (news && message.kind !== 3) messageNews(message)
    }
    // where a message was heard already: in the open conversation and on servers nothing is counted
    property var rung: ({})
    function messageNews(message) {
        if (!wantsNews(message)) return     // only conversations ring, not every server's traffic, unless it names you
        const count = unread[message.channel] ?? 0
        const first = count > 0 ? count === 1 : !rung[message.channel]
        rung[message.channel] = true
        const id = (message.attachments ?? []).length ? "fileIncoming" : first ? "firstMessage" : "message"
        happened(id, message.author.name)
        if (eventState(id).visual) notifyMessage(message)
    }

    property list<QtObject> parts: [
    MediaPlayer {
        id: sound
        audioOutput: AudioOutput {}
        onMediaStatusChanged: if (app.quitting && mediaStatus === MediaPlayer.EndOfMedia) Qt.quit()
    },
    Connections {
        target: core
        function onEvent(event) {
            switch (event.event) {
            case "signed_out":
                if (app.state === "ready") app.happened("signOut")
                app.state = "signedOut"
                app.me = null
                app.conversations = []
                app.servers = []
                app.serverChannels = ({})
                app.features = []
                app.pins = null
                app.stickers = null
                app.stickersAsked = false
                app.leaving = ""
                app.friends = []
                app.blocked = []
                app.nicknames = ({})
                app.drafting = false
                for (const name in app.windows) app.windows[name].hide()
                app.requests = []
                app.requestsKnown = false
                app.rung = ({})
                app.messages = ({})
                app.unread = ({})
                app.discordUnread = ({})
                app.rooms = ({})
                app.replying = null
                app.editing = null
                app.activeCall = null
                app.incomingChannel = ""
                app.openChannel = ""
                app.drafts = ({})
                app.onTheWay = ({})
                app.page = "contacts"
                app.ringWith("")
                app.loginProblem = event.reason ?? ""
                break
            case "connecting":
                app.state = "connecting"
                app.mfa = null
                break
            case "ready":
                app.me = event.user
                app.features = event.features ?? []
                app.conversations = app.renamedIn(event.conversations)
                app.placeServers(event.servers ?? [])
                // (Discord sends this again when a lost connection couldn't be resumed)
                if (app.state !== "ready") app.happened("signIn")
                app.state = "ready"
                app.readySince = Date.now()
                app.applyAudio()
                app.applyVolumes()
                if (app.prefs.openHomeOnStart) app.page = "home"
                if (openOnStart !== "") app.open(openOnStart)
                if (startPage !== "") app.page = startPage
                if (startPage === "profile") app.profileUser = app.me.id
                if (shotWindow === "prefs") { app.showPreferences(startPage === "details" ? "notifications" : "general"); if (startPage === "details") { preferences.tab = "details"; app.page = "contacts" } }
                // DIALTONE_SHOT_WINDOW=call: a made-up call with the first conversation
                if (shotWindow === "call" || shotWindow === "callcompact") app.startCall(openOnStart || (app.conversations[0]?.id ?? ""))
                if (shotWindow === "echo") app.startCall(app.echoId)
                if (shotWindow === "incoming")
                    app.callReport({ incoming: app.conversations[0]?.id ?? "", active: null, speaking: [] })
                if (shotWindow === "notification") notification.stay = 60000
                if (shotWindow === "notification")
                    notification.show({ channel: "", name: "Jamie Lee", text: "Did you get the photos from Saturday?", avatar: "" })
                break
            case "friends": {
                const names = {}
                for (const f of event.friends) if (f.nickname) names[f.id] = f.nickname
                app.takeNames(names)
                app.friends = event.friends.map(f => app.renamed(f))
                app.blocked = event.blocked ?? []
                break
            }
            case "unread": {
                // muted in Discord (the fourth, not sent by older cores): only what names you counts
                for (const id in event.channels) {
                    const state = event.channels[id]
                    if (state[3]) event.channels[id] = [false, state[2], state[2]]
                }
                app.discordUnread = event.channels
                // the counts on conversations come from Discord, so they match the phone
                const next = {}
                for (const conversation of app.conversations) {
                    const state = event.channels[conversation.id]
                    const count = state ? Math.max(state[1], state[0] ? 1 : 0) : 0
                    const kept = app.keptUnread === conversation.id
                    // Notification Settings: "Mark unread messages as read immediately"
                    if (state && app.notifyRules[conversation.id]?.read && !kept) app.markRead(conversation.id, true)
                    else if (count && (app.onScreen !== conversation.id || kept)) next[conversation.id] = count
                }
                for (const id in app.notifyRules) {
                    if (app.notifyRules[id].read && event.channels[id] && app.keptUnread !== id && !app.conversations.some(c => c.id === id)) app.markRead(id, true)
                }
                app.unread = next
                // a message on screen is reported after it was shown: read, now that it counts
                if (event.channels[app.onScreen] && app.onScreen in app.messages && app.onScreen !== app.keptUnread) app.markRead(app.onScreen)
                break
            }
            case "rooms":
                app.rooms = event.channels
                break
            case "audio":
                app.audio = event
                break
            case "audio_level":
                app.micLevel = event.level
                break
            case "search":
                if (app.search && app.search.channel === event.channel)
                    app.search = Object.assign({}, app.search, { busy: !!event.indexing, total: event.total, hits: event.hits,
                        error: event.error ?? (event.indexing ? "Discord is still indexing this conversation; try again in a moment." : "") })
                break
            case "members":
                if (app.members && app.members.channel === event.channel) app.members = event
                break
            case "profile":
                if (event.user && event.user.id === app.profileUser) app.profileData = event.loading || event.error ? null : event
                break
            case "servers": {
                const place = app.serverChannels[app.openChannel]
                app.placeServers(event.servers)
                if (app.leaving === "" || app.servers.some(s => s.id === app.leaving)) break
                if (place?.server.id === app.leaving) {
                    app.openChannel = ""
                    if (["conversation", "search"].includes(app.page)) app.page = "contacts"
                }
                app.leaving = ""
                break
            }
            case "leave_failed":
                app.leaving = ""
                app.failed("soundMessages")
                core.notify("You are still on this server", event.error ?? "Discord didn't take it.", "")
                break
            case "stickers":
                app.stickers = event
                break
            case "pins":
                if (app.pins?.channel === event.channel) {
                    const had = new Set(app.pins.hits.map(h => h.id))
                    app.pins = { channel: event.channel, hits: app.pins.hits.concat(event.hits.filter(h => !had.has(h.id))),
                                 more: event.more ?? null, busy: false, error: event.error ?? "" }
                }
                break
            case "pinned":
                if (!event.ok) {
                    app.failed("soundMessages")
                    core.notify(event.pinned ? "Message not pinned" : "Message still pinned", event.error ?? "Discord didn't take it.", "")
                } else if (app.pins?.channel === event.channel) {
                    if (event.pinned) app.loadPins(event.channel)
                    else app.pins = Object.assign({}, app.pins, { hits: app.pins.hits.filter(h => h.id !== event.message) })
                }
                break
            case "threads":
                app.threads = event.parents
                app.placeServers(app.servers)
                break
            case "forum":
                if (event.channel === app.openChannel || event.channel === app.forum?.channel) app.forum = event
                break
            case "thread_created":
                if (event.error) {
                    app.making = { parent: event.parent, error: event.error }
                    app.actionProblem = event.error
                    app.failed("soundMessages")
                    break
                }
                app.making = null
                // (its own report comes a moment later: it is known here at once)
                if (!(event.id in app.serverChannels)) {
                    const next = Object.assign({}, app.threads)
                    next[event.parent] = [{ id: event.id, name: event.name, kind: 11, joined: true, count: 0, last_time: Date.now() }].concat(next[event.parent] ?? [])
                    app.threads = next
                    app.placeServers(app.servers)
                }
                app.open(event.id)
                break
            case "invite":
                if (event.error) app.invite = Object.assign({}, app.invite ?? {}, { busy: false, joining: false, error: event.error })
                else app.invite = { code: event.code, name: event.name ?? "a server", about: event.about ?? "", icon: event.icon ?? "",
                                    voice: event.voice ?? "", busy: false }
                break
            case "joined":
                if (event.ok) { app.invite = null }
                else app.invite = Object.assign({}, app.invite ?? {}, { joining: false, error: event.error ?? "Couldn't join." })
                break
            case "reaction":
                app.applyReaction(event.channel, event.message, event.emoji, event.custom, event.user, event.add, false)
                break
            case "reaction_clear":
                app.applyReaction(event.channel, event.message, event.emoji, null, "", false, true)
                break
            case "own_profile":
                app.ownProfile = event
                if (event.error) app.ownProfileProblem = event.error
                break
            case "own_profile_failed":
                app.ownProfileProblem = event.message
                break
            case "me":
                app.me = event.user
                break
            case "frame": {
                const frames = Object.assign({}, app.frames)
                frames[event.kind + "-" + event.user] = "file://" + event.path + "?" + event.n
                app.frames = frames
                break
            }
            case "privacy":
                app.privacy = event
                break
            case "people": {
                event.conversations = app.renamedIn(event.conversations)
                // new groups and conversations come in here; Recent keeps Discord's order
                const known = new Map(app.conversations.map(c => [c.id, c]))
                const fresh = event.conversations.filter(c => !known.has(c.id))
                const gone = new Set(app.conversations.map(c => c.id).filter(id => !event.conversations.some(c => c.id === id)))
                if (fresh.length || gone.size)
                    app.conversations = fresh.concat(app.conversations.filter(c => !gone.has(c.id)))
                else {
                    // names and people of groups change too
                    app.conversations = app.conversations.map(c => Object.assign({}, c, event.conversations.find(n => n.id === c.id), { last_time: c.last_time }))
                }
                const asked = app.requests.filter(r => r.incoming).map(r => r.user.id)
                app.requests = event.requests
                // those there before signing in aren't news
                const who = app.requestsKnown ? event.requests.find(r => r.incoming && !asked.includes(r.user.id))?.user : null
                app.requestsKnown = true
                if (who) {
                    app.happened("request", who.name)
                    if (app.eventState("request").visual) app.showNews(who, "sends a contact request", "")
                }
                // a group you just made opens
                if (fresh.length === 1 && fresh[0].kind === "group" && app.awaitingGroup) {
                    app.awaitingGroup = false
                    app.open(fresh[0].id)
                }
                break
            }
            case "open":
                app.open(event.channel)
                break
            case "action_failed":
                app.failed("soundMessages")
                app.actionProblem = event.message ?? "That didn't work."
                if (app.actionAsked) core.notify(app.appName, app.actionProblem, app.appIcon)
                app.actionAsked = false
                break
            case "upload_progress":
                app.uploads = Object.assign({}, app.uploads, { [event.nonce]: event.total ? event.sent / event.total : 0 })
                break
            case "call":
                app.callReport(event)
                break
            case "call_failed":
                app.ringWith("")
                app.answering = ""
                app.answerTimer.stop()
                app.failed("soundCalls")
                break
            case "own_presence":
                app.myStatus = event.status
                app.myMood = event.mood ?? ""
                break
            case "presence": {
                const presence = Object.assign({}, app.presence)
                const moods = Object.assign({}, app.moods)
                const since = Object.assign({}, app.moodSince)
                let times = {}, dated = false
                try { times = JSON.parse(app.prefs.moodTimes) } catch (error) {}
                for (const update of event.updates) {
                    if (update.status !== undefined) presence[update.user] = update.status ?? "offline"
                    if (update.mood !== undefined) {
                        const mood = update.mood ?? ""
                        // a mood that changes while they are online is news for Skype Home, and its date is
                        // kept for the next time; one already set, or set while they were away, has none
                        // (going offline empties the mood: that isn't a change)
                        const here = (app.presence[update.user] ?? "offline") !== "offline"
                        if (mood !== "") {
                            const key = String(Qt.md5(mood))
                            if (here && update.user in moods && moods[update.user] !== mood) { times[update.user] = [key, Date.now()]; dated = true }
                            if (times[update.user]?.[0] === key) since[update.user] = times[update.user][1]
                            else delete since[update.user]
                        }
                        moods[update.user] = mood
                    }
                }
                app.moodSince = since
                // (the latest 300)
                if (dated) {
                    for (const user of Object.keys(times).sort((a, b) => times[b][1] - times[a][1]).slice(300)) delete times[user]
                    app.prefs.moodTimes = JSON.stringify(times)
                }
                const were = app.presence
                app.presence = presence
                app.contactsTurned(were, presence)
                app.moods = moods
                break
            }
            case "message":
                app.addMessage(event.message, true)
                // the conversation on screen is read as it comes in
                if (app.onScreen === event.message.channel && app.keptUnread !== event.message.channel) app.markRead(event.message.channel)
                break
            case "send_result": {
                app.pictureSent(event.nonce)
                const words = app.onTheWay[event.nonce]
                delete app.onTheWay[event.nonce]
                if (event.ok) {
                    if ((event.message.attachments ?? []).length) app.happened("fileDone")
                    app.addMessage(event.message, false)
                } else {
                    if (event.nonce in app.uploads) app.happened("fileFailed")
                    app.dropPending(event.channel, event.nonce)
                    if (words) {
                        app.keepDraft(words.channel, words.text + (app.drafts[words.channel] ? "\n" + app.drafts[words.channel] : ""))
                        app.draftReturned(words.channel)
                    }
                    core.notify("Message not sent", (event.error ?? "Discord didn't take it.") + (words ? "\nIt is back in the message field." : ""), "")
                }
                break
            }
            case "message_update": {
                const list = app.messages[event.channel] ?? []
                const found = list.find(m => m.id === event.id)
                // a link's preview comes after its message, and is no edit
                if (found && (event.text !== undefined || event.embeds !== undefined || event.attachments !== undefined)) {
                    if (event.text !== undefined) found.text = event.text
                    if (event.edited !== false && event.text !== undefined) found.edited = true
                    if (event.embeds !== undefined) found.embeds = event.embeds
                    if (event.attachments !== undefined) found.attachments = event.attachments
                    if (event.reactions !== undefined) found.reactions = event.reactions
                    app.messagesRevision++
                    app.messageChanged(event.channel, event.id)
                }
                break
            }
            case "message_delete": {
                const list = app.messages[event.channel] ?? []
                app.messages[event.channel] = list.filter(m => m.id !== event.id)
                app.messagesRevision++
                app.messageChanged(event.channel, event.id)
                break
            }
            case "history": {
                // Discord answers newest first
                const page = event.messages.slice().reverse()
                if (!app.serverChannels[event.channel]) for (const m of page) if (m.author) m.author = app.renamed(m.author)
                const list = app.messages[event.channel] ?? []
                const known = new Set(list.map(m => m.id))
                const fresh = page.filter(m => !known.has(m.id))
                app.messages[event.channel] = fresh.concat(list)
                app.messagesRevision++
                // an older page that brought nothing new: the conversation's beginning
                const asked = app.olderAsked[event.channel]
                if (asked) {
                    const next = Object.assign({}, app.olderAsked); delete next[event.channel]; app.olderAsked = next
                    if (!fresh.length) app.historyEnd = Object.assign({}, app.historyEnd, { [event.channel]: true })
                }
                app.historyLoaded(event.channel, !!asked)
                break
            }
            case "typing":
                if (!app.me || event.user !== app.me.id) {
                    const typing = Object.assign({}, app.typing)
                    typing[event.channel] = { user: event.user, until: Date.now() + 9000 }
                    app.typing = typing
                }
                break
            case "mfa":
                app.mfa = event
                app.loginProblem = ""
                break
            case "login_failed":
                app.loginProblem = event.message
                break
            case "captcha":
                app.loginProblem = "Discord wants to check you're a person: pass the verification in the window that opened."
                break
            case "captcha_done":
                app.loginProblem = ""
                break
            case "qr":
                app.qr = { svg: event.svg, scanned: "" }
                break
            case "qr_scanned":
                app.qr = { svg: app.qr?.svg ?? "", scanned: event.name ?? "your phone" }
                break
            case "qr_stopped":
                app.qr = null
                app.loginProblem = event.message
                break
            }
        }
    },
    LoginWindow {
        id: login
        store: app
        visible: app.state === "signedOut" || app.state === "starting" || (app.state === "connecting" && !main.visible)
    },
    MainWindow {
        id: main
        store: app
        visible: app.state === "ready" && !app.mainHidden
        // with Skype kept in the menu bar the window only hides; otherwise closing it quits
        onClosing: close => {
            if (app.prefs.keepInMenuBar && app.prefs.showInMenuBar) { close.accepted = false; app.mainHidden = true }
            else app.quit()
        }
    },
    Tray {
        store: app
    },
    CallFullscreenWindow {
        store: app
    },
    // the call while the window is elsewhere: after a moment away, so switching back and
    // forth doesn't flash it
    MiniCallPanel {
        id: miniCall
        store: app
        readonly property bool away: app.prefs.miniCall && !!app.activeCall && !app.callFullscreen && (!main.visible || !main.active)
        onAwayChanged: if (away) miniDelay.restart(); else { miniDelay.stop(); wanted = false }
    },
    Timer { id: miniDelay; interval: 1200; onTriggered: miniCall.wanted = miniCall.away },
    NotificationPopup {
        id: notification
        store: app
        onChosen: channel => {
            if (channel === "") app.page = "contacts"
            else app.open(channel)
            app.showMain()
        }
    },
    IncomingCallPanel {
        id: incoming
        store: app
        onAnswer: (call, video) => {
            // (one call at a time: Discord's or Echo's ends first)
            if (call?.bluetooth) {
                if (app.activeCall && !app.activeCall.phone) {
                    app.hangUp()
                    if (app.activeCall) app.callReport({ incoming: app.incomingChannel, active: null, speaking: [] })
                }
                phone.answer(); app.ringWith(""); return
            }
            if (call?.phone) { phone.muteRinger(); app.ringWith(""); return }
            app.answer()
            app.showMain()
        }
        onDecline: call => {
            if (call?.bluetooth) { phone.hangUp(); incoming.call = null; app.ringWith(""); return }
            if (call?.phone) { incoming.call = null; app.ringWith(""); return }
            app.decline()
        }
    },
    PreferencesWindow {
        id: preferences
        store: app
    },
    // DIALTONE_SHOT: a picture of the window that shows, a few seconds in, then quit
    Timer {
        running: shotPath !== ""
        interval: 9000
        onTriggered: {
            const target = shotWindow === "prefs" ? preferences : shotWindow === "incoming" ? incoming
                         : shotWindow === "notification" ? notification : main.visible ? main : login
            console.log("dialtone: taking the picture of", main.visible ? "the main window" : "the sign-in window")
            const started = target.contentItem.grabToImage(result => {
                result.saveToFile(shotPath)
                Qt.quit()
            })
            if (!started) Qt.quit()
        }
    }
    ]
}
