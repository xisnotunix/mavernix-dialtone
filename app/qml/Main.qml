// What the windows share: who is signed in, the conversations, friends, presence and
// the messages of each conversation, kept from dialtone-core's events. The sign-in window
// shows while nobody is signed in, the main window (Skype 6's "M5" window) after.

import QtQuick
import QtMultimedia
import QtCore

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
    // Preferences: what the core says of the devices, and Discord's privacy settings
    property var audio: null
    property var privacy: null
    function applyAudio() {
        core.send({ cmd: "audio", input: prefs.audioInput, output: prefs.audioOutput,
                    input_percent: prefs.inputPercent, output_percent: prefs.outputPercent, profile: prefs.voiceProfile })
    }
    // asked of the window by the menu bar: the open conversation's file dialog / Add People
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
        if (state === "ready") {
            play("Logout")
            quitTimer.start()
        } else Qt.quit()
    }
    // it ends when the sound has played out; this only in case the sound never finishes
    readonly property Timer quitTimer: Timer { interval: 6000; onTriggered: Qt.quit() }
    function stepConversation(step) {
        const list = conversations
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
        try { favorites = JSON.parse(kept.favorites) } catch (error) { favorites = [] }
        try { lists = JSON.parse(prefs.contactLists) } catch (error) { lists = [] }
        try { eventChanges = JSON.parse(prefs.eventSettings) } catch (error) { eventChanges = {} }
    }
    // Preferences › Notifications, kept between runs
    readonly property Settings prefs: Settings {
        category: "notifications"
        property bool notifyVisual: true
        property string notifyUsing: "builtin"      // or "center"
        property string notifyPosition: "topRight"  // or "bottomRight"
        property bool soundCalls: true
        property bool soundMessages: true
        property bool soundAvailability: false
        // Details: what each event does where it differs from `events`, as JSON {id: {sound, play, ...}}
        property string eventSettings: "{}"
        // the user's own contact lists, as JSON [{name, members: [user id]}]
        property string contactLists: "[]"
        // Messaging: emoticons drawn as pictures, members' names in their role's colour
        property bool showEmoticons: true
        property bool animateEmoticons: true
        property bool roleColors: true
        property bool sendWithEnter: true
        property bool contactsGrid: true
        // General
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
        // Audio/Video: the devices chosen ("" the system's own), levels, voice processing
        property string audioInput: ""
        property string audioOutput: ""
        property int inputPercent: 100
        property int outputPercent: 100
        property string voiceProfile: "VoiceIsolation"
        // Privacy (Discord's own settings go through the core)
        property bool sendTyping: true
        property bool sendReadReceipts: true
    }
    // --- Notifications › Details: the events (Skype's, those that happen here), their sounds,
    // the words spoken; "visual" where a built-in notification can show it
    readonly property var events: [
        { id: "signIn", title: "When I Sign In", sound: "Login", says: "You have signed in." },
        { id: "signOut", title: "When I Sign Out", sound: "Logout", says: "You have signed out." },
        "-",
        { id: "available", title: "Contact Becomes Available", sound: "Contact Available", kind: "soundAvailability", says: "@ is available.", visual: false },
        { id: "unavailable", title: "Contact Becomes Unavailable", sound: "Contact Unavailable", kind: "soundAvailability", says: "@ is unavailable.", visual: false },
        "-",
        { id: "incomingCall", title: "Incoming Call", sound: "Incoming Call", kind: "soundCalls", says: "Call from @.", repeats: true },
        { id: "callWaiting", title: "Incoming Call – Call Waiting", sound: "Call Waiting", kind: "soundCalls", says: "Call from @." },
        { id: "connecting", title: "Call Connecting", sound: "Connection", kind: "soundCalls", says: "Connecting.", play: false },
        { id: "outgoingCall", title: "Outgoing Call", sound: "Outgoing Call", kind: "soundCalls", says: "Calling @.", repeats: true },
        { id: "hangUp", title: "Hang Up", sound: "Hangup", kind: "soundCalls", says: "Call ended." },
        { id: "remoteHangUp", title: "Remote Party Hung Up", sound: "Remote Hangup", kind: "soundCalls", says: "@ has hung up." },
        "-",
        { id: "firstMessage", title: "First Message Received", sound: "First Message Received", kind: "soundMessages", says: "Message from @.", visual: true },
        { id: "message", title: "Message Received", sound: "Message Received", kind: "soundMessages", says: "Message from @.", visual: true },
        { id: "messageSent", title: "Message Sent", sound: "Message Sent", kind: "soundMessages", says: "Message sent." },
        "-",
        { id: "request", title: "Contact Request Received", sound: "Authorisation Request Received", says: "Contact request from @.", visual: true },
        "-",
        { id: "fileIncoming", title: "Incoming File Transfer", sound: "Incoming File Transfer", kind: "soundMessages", says: "@ has sent a file.", visual: true },
        { id: "fileDone", title: "File Transfer Completed", sound: "File Transfer Complete", says: "File sent." },
        { id: "fileFailed", title: "File Transfer Failed", sound: "File Transfer Failed", says: "The file was not sent." }
    ]
    property var eventChanges: ({})
    // an event as it stands: {id, title, play, sound, repeat, bounce, bounceRepeat, speak, says, visual}
    function eventState(id) {
        const plain = events.find(e => e.id === id)
        return Object.assign({ play: true, repeat: !!plain.repeats, bounce: false, bounceRepeat: false, speak: false, visual: false },
                             plain, { showable: plain.visual !== undefined, group: plain.kind ?? "" }, eventChanges[id] ?? {})
    }
    function changeEvent(id, change) {
        const next = Object.assign({}, eventChanges)
        next[id] = Object.assign({}, next[id] ?? {}, change)
        eventChanges = next
        prefs.eventSettings = JSON.stringify(next)
    }
    // the sound an event makes now, "" for none (Overview turns whole kinds off)
    function eventSound(id) {
        const e = eventState(id)
        return e.play && (e.group === "" || prefs[e.group]) ? e.sound : ""
    }
    // an event happens: its sound (unless it rings), the Dock's icon, the words
    function happened(id, who, quiet) {
        const e = eventState(id)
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
        if (!prefs.notifyVisual) return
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
        if (profileData && profileData.user && profileData.user.id === id) return profileData.user
        const member = (members?.rows ?? []).find(r => r.user && r.user.id === id)
        if (member) return member.user
        if (me && me.id === id) return me
        for (const c of conversations) for (const r of c.recipients) if (r.id === id) return r
        return friends.find(f => f.id === id) ?? { id: id, name: "Someone", avatar: null }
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
        callReport({ incoming: null, active: echoCall, speaking: [] })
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
        callReport({ incoming: null, active: null, speaking: [] })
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
    function setMuted(muted) { core.send({ cmd: "mute", muted: muted, deafened: false }) }
    function answer() { core.send({ cmd: "answer", channel: incomingChannel }) }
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
        const id = name === "Incoming Call" ? "incomingCall" : name === "Outgoing Call" ? "outgoingCall" : ""
        if (name !== ringing) {
            ringing = name
            if (id !== "") happened(id, id === "incomingCall" ? (incoming.call?.name ?? callerOf(incomingChannel)?.name) : title(conversation(activeCall?.channel ?? "")), true)
        }
        const chosen = id !== "" ? eventSound(id) : ""
        ring.loops = id !== "" && eventState(id).repeat ? MediaPlayer.Infinite : 1
        const source = chosen !== "" ? assets + "sounds/" + chosen + ".ogg" : ""
        if (ring.source.toString() === source) return
        ring.stop()
        ring.source = source
        if (source !== "") ring.play()
    }
    property bool wasAnswered: false
    property string waitingCall: ""
    function callReport(event) {
        // Discord's reports don't end the Echo call or the phone's
        if ((echoPhase !== "" && event.active !== echoCall || phoneCallOn && !(event.active?.phone)) && !event.active) {
            incomingChannel = event.incoming ?? ""
            return
        }
        const before = activeCall
        incomingChannel = event.incoming ?? ""
        speaking = event.speaking ?? []
        sharing = event.sharing ?? false
        shareStatus = event.share_status ?? ""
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
        if (activeCall && !before && !activeCall.guild) happened("connecting", "", waitingForOthers(activeCall))
        if (activeCall?.phase === "Connected" && cameraWanted) { cameraWanted = false; setCamera(true) }
        // the others gone from a call that was answered: they hung up (and it doesn't ring them again)
        const leftAlone = !!before && !!activeCall && !activeCall.phone && !waitingForOthers(before) && waitingForOthers(activeCall)
        if (leftAlone) happened("remoteHangUp", title(conversation(activeCall.channel)))
        if (!activeCall || !waitingForOthers(activeCall)) wasAnswered = !!activeCall
        // a call while you are in one
        if (incomingChannel !== "" && activeCall && incomingChannel !== waitingCall) happened("callWaiting", callerOf(incomingChannel)?.name)
        waitingCall = activeCall ? incomingChannel : ""
        // what rings: an incoming call; or our call while it waits for an answer
        if (incomingChannel !== "" && !activeCall) ringWith("Incoming Call")
        else if (activeCall && !activeCall.phone && waitingForOthers(activeCall) && !wasAnswered && prefs.ringback) ringWith("Outgoing Call")
        else ringWith("")
        incoming.call = incomingChannel !== "" && !activeCall && prefs.incomingPanel ? callerOf(incomingChannel) : null
        // Preferences › Calls: answered on its own after a moment
        if (incomingChannel !== "" && !activeCall && prefs.autoAnswer) autoAnswer.restart()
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
        if (!prefs.notifyVisual) return
        if (main.active && page === "conversation" && openChannel === message.channel) return
        const conversation = conversations.find(c => c.id === message.channel)
        const place = serverChannels[message.channel]
        const name = conversation && conversation.kind === "group" ? message.author.name + " in " + title(conversation)
            : place ? message.author.name + " in " + (place.parent ? "" : "#") + place.channel.name : message.author.name
        const text = message.text || ((message.attachments ?? []).length ? "Sent a file" : "")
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
                app.ringWith("Incoming Call")
                incoming.call = { phone: true, number: number, name: who + "  (phone)", avatar: null }
            } else {
                if (incoming.call?.phone && !incoming.call?.bluetooth) { incoming.call = null; app.ringWith("") }
                if (event === "missedCall") core.notify("Missed call", who + " called your phone.", "")
            }
        }
    }
    // the phone's call over Bluetooth, shown as a Skype call: "tel:<number>"
    property bool phoneCallOn: false
    property var lastPhoneCall: ({})
    function phoneCallObject(c) {
        const active = c.state === "active" || c.state === "held"
        return { channel: "tel:" + (c.number || "unknown"), guild: null, phone: true, muted: false, deafened: false, camera: false,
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
            if (state === "" && (before.state === "incoming" || before.state === "waiting"))
                core.notify("Missed call", (before.name || before.number || "Someone") + " called your phone.", "")
            if (state === "incoming" || state === "waiting") {
                app.ringWith("Incoming Call")
                incoming.call = { phone: true, bluetooth: true, number: c.number, name: (c.name || c.number || "Unknown number"), avatar: null }
                return
            }
            if (incoming.call?.bluetooth) { incoming.call = null; app.ringWith("") }
            if (state === "") {
                if (app.phoneCallOn) {
                    app.phoneCallOn = false
                    app.callReport({ incoming: null, active: null, speaking: [] })
                }
                return
            }
            // dialling, ringing at their end, talking, on hold
            app.phoneCallOn = true
            app.callReport({ incoming: null, active: app.phoneCallObject(c), speaking: [] })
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
        openChannel = channel
        page = "conversation"
        if (channel.startsWith("sms:") && !(channel in messages)) {
            messages[channel] = []
            phone.loadThread(Number(channel.slice(4)))
        }
        if ((channel.startsWith("smsto:") || channel.startsWith("tel:")) && !(channel in messages)) messages[channel] = []
        if (channel === echoId && !(channel in messages)) {
            messages[channel] = []
            echoSay(("Hello, this is Echo, the " + appName + " sound test service. Call me to test your microphone and speakers."))
        }
        if (unread[channel]) {
            const next = Object.assign({}, unread)
            delete next[channel]
            unread = next
        }
        // a forum has posts in place of messages
        if (isForum(channel)) {
            if (forum?.channel !== channel) forum = { channel: channel, posts: [], tags: [], loading: true, more: false, can_post: false, needs_tag: false, error: null }
            core.send({ cmd: "forum", channel: channel })
        } else if (!(channel in messages)) core.send({ cmd: "history", channel: channel })
        replying = null
        editing = null
        markRead(channel)
    }
    // Discord hears it's been read (so the phone's count goes too)
    function markRead(channel) {
        if (!prefs.sendReadReceipts || channel === echoId) return
        const list = messages[channel] ?? []
        const last = list.length ? list[list.length - 1] : null
        const lastId = last && !last.pending && !last.localKind ? last.id : (conversation(channel)?.last_message ?? "")
        if (lastId && discordUnread[channel]) core.send({ cmd: "read", channel: channel, message: lastId })
    }
    // older messages, asked when the chat is scrolled to its top
    // a search in a conversation's messages: {channel, query, total, hits, busy, error}
    property var search: null
    function searchMessages(query) {
        if (openChannel === "" || openChannel === echoId) return
        search = { channel: openChannel, query: query, total: 0, hits: [], busy: true, error: "" }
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
    }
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
        const nonce = String(Date.now()) + String(Math.floor(Math.random() * 1000))
        const reply = replying && replying.channel === channel ? replying.id : undefined
        core.send({ cmd: "send", channel: channel, text: text, nonce: nonce, reply: reply })
        replying = null
        happened("messageSent")
    }

    // Skype's own sounds (.ogg copies of its .m4a)
    function play(name) {
        sound.source = assets + "sounds/" + name + ".ogg"
        sound.play()
    }
    function addMessage(message, notify) {
        // a server's channel keeps messages only once it has been opened (its history comes then)
        const direct = conversations.some(c => c.id === message.channel) || message.channel === echoId
            || message.channel.startsWith("sms") || message.channel.startsWith("tel:")
        const namesYou = !!me && message.author.id !== me.id
            && ((message.mentions ?? []).includes(me.id) || message.mention_everyone === true)
        if (!direct && !(message.channel in messages)) {
            // a server's channel not opened yet: only a message naming you is news
            if (notify && namesYou) {
                messageNews(message)
            }
            return
        }
        const list = messages[message.channel] ?? []
        if (list.some(m => m.id === message.id)) return
        // a sent message replaces its stand-in, found by nonce
        const pending = message.nonce ? list.findIndex(m => m.pending && m.nonce === message.nonce) : -1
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
        if (notify && direct && me && message.author.id !== me.id && !(page === "conversation" && openChannel === message.channel)) {
            const next = Object.assign({}, unread)
            next[message.channel] = (next[message.channel] ?? 0) + 1
            unread = next
        }
        // only conversations ring, not every server's traffic, unless it names you
        if (notify && (direct || namesYou) && me && message.author.id !== me.id) {
            messageNews(message)
        }
    }
    function messageNews(message) {
        const id = (message.attachments ?? []).length ? "fileIncoming" : (unread[message.channel] ?? 0) > 1 ? "message" : "firstMessage"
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
                app.friends = []
                app.messages = ({})
                app.unread = ({})
                app.discordUnread = ({})
                app.rooms = ({})
                app.replying = null
                app.editing = null
                app.activeCall = null
                app.incomingChannel = ""
                app.openChannel = ""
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
                app.conversations = event.conversations
                app.placeServers(event.servers ?? [])
                app.state = "ready"
                app.readySince = Date.now()
                app.happened("signIn")
                app.applyAudio()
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
            case "friends":
                app.friends = event.friends
                break
            case "unread": {
                app.discordUnread = event.channels
                // the counts on conversations come from Discord, so they match the phone
                const next = {}
                for (const conversation of app.conversations) {
                    const state = event.channels[conversation.id]
                    if (state && !(app.page === "conversation" && app.openChannel === conversation.id))
                        next[conversation.id] = Math.max(state[1], state[0] ? 1 : 0)
                }
                app.unread = next
                break
            }
            case "rooms":
                app.rooms = event.channels
                break
            case "audio":
                app.audio = event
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
            case "servers":
                app.placeServers(event.servers)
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
                    app.play("Call Error 1")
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
                if (event.ok) { app.invite = null; app.play("Login") }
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
                const incomingBefore = app.requests.filter(r => r.incoming).length
                app.requests = event.requests
                if (event.requests.filter(r => r.incoming).length > incomingBefore && incomingBefore >= 0 && app.state === "ready")
                    {
                        const who = event.requests.find(r => r.incoming)?.user
                        app.happened("request", who?.name)
                        if (who && app.eventState("request").visual) app.showNews(who, "sends a contact request", "")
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
                app.play("Call Error 1")
                app.actionProblem = event.message ?? "That didn't work."
                break
            case "upload_progress":
                app.uploads = Object.assign({}, app.uploads, { [event.nonce]: event.total ? event.sent / event.total : 0 })
                break
            case "call":
                app.callReport(event)
                break
            case "call_failed":
                app.ringWith("")
                app.play("Call Error 1")
                break
            case "own_presence":
                app.myStatus = event.status
                app.myMood = event.mood ?? ""
                break
            case "presence": {
                const presence = Object.assign({}, app.presence)
                const moods = Object.assign({}, app.moods)
                const since = Object.assign({}, app.moodSince)
                for (const update of event.updates) {
                    if (update.status !== undefined) presence[update.user] = update.status ?? "offline"
                    if (update.mood !== undefined) {
                        const mood = update.mood ?? ""
                        // a mood that changes now is news for Skype Home; one already set has no date
                        if (update.user in moods && moods[update.user] !== mood) since[update.user] = Date.now()
                        moods[update.user] = mood
                    }
                }
                app.moodSince = since
                const were = app.presence
                app.presence = presence
                app.contactsTurned(were, presence)
                app.moods = moods
                break
            }
            case "message":
                app.addMessage(event.message, true)
                // the conversation on screen is read as it comes in
                if (app.page === "conversation" && app.openChannel === event.message.channel) app.markRead(event.message.channel)
                break
            case "send_result":
                if (event.ok) {
                    if ((event.message.attachments ?? []).length) app.happened("fileDone")
                    app.addMessage(event.message, false)
                } else {
                    if (event.nonce in app.uploads) app.happened("fileFailed"); else app.play("Call Error 1")
                    app.dropPending(event.channel, event.nonce)
                    core.notify("Message not sent", event.error ?? "Discord didn't take it.", "")
                }
                break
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
            if (call?.bluetooth) { phone.answer(); app.ringWith(""); return }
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
