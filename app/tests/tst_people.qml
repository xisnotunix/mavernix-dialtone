// The store, its contacts, menus and event settings, against a core made of a signal:
//   qmltestrunner -input app/tests/tst_people.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
import QtQuick
import QtTest
import QtMultimedia
import "../qml"

Item {
    id: root
    width: 850; height: 600
    readonly property string projectUrl: Qt.resolvedUrl("../../")
    readonly property string shotWindow: ""
    readonly property string shotPath: ""
    readonly property string startPage: ""
    readonly property string openOnStart: ""
    property var sent: []
    property var spoken: []
    property var store: null
    QtObject {
        id: core
        signal event(var event)
        signal activateRequested()
        signal echoRecorded(double loudest)
        signal echoPlayed()
        signal echoLevel(double level)
        signal filesChosen(var paths)
        property bool running: true
        function send(command) { root.sent.push(command) }
        function speak(text) { root.spoken.push(text) }
        function readText(path) {
            const request = new XMLHttpRequest()
            request.open("GET", root.projectUrl + path, false); request.send()
            return request.responseText
        }
        function copy(text) {}
        function notify(title, body, icon) {}
        function setBadge(count) {}
        function showAs(name, icon) {}
        function autostart() { return false }
        function setAutostart(on) {}
        function placeLayer(window, right, top) {}
        function logPath() { return "" }
    }
    readonly property alias core: core
    QtObject {
        id: phone
        property var device: ({})
        property var btCall: null
        property bool bluetooth: false
        signal message(var m)
        signal call(string event, string number, string name)
        function loadThreads() {}
        function nameOf(number) { return "" }
    }
    readonly property alias phone: phone
    // a folder for pictures of what the tests open, "" for none
    readonly property string pictures: ""

    Loader { id: page; anchors.fill: parent }

    TestCase {
        name: "People"
        when: windowShown
        readonly property var ann: ({ id: "11", name: "Ann", username: "ann", avatar: null })
        readonly property var ben: ({ id: "12", name: "Ben", username: "ben", avatar: null })
        readonly property var cat: ({ id: "13", name: "Cat", username: "cat", avatar: null })
        readonly property var me: ({ id: "1", name: "Alex", username: "alex", avatar: null })
        function initTestCase() {
            const made = Qt.createComponent("../qml/Main.qml")
            verify(made.status === Component.Ready, made.errorString())
            root.store = made.createObject(root)
            verify(root.store)
            store.prefs.contactLists = "[]"; store.prefs.eventSettings = "{}"
            store.prefs.soundCalls = true; store.prefs.soundMessages = true; store.prefs.ringback = true
            store.lists = []; store.eventChanges = ({})
            core.event({ event: "ready", user: me, servers: [], conversations: [
                { id: "101", kind: "direct", recipients: [ann], last_time: 1 },
                { id: "102", kind: "group", name: "Trip", recipients: [ann, ben, cat], last_time: 1 }] })
            core.event({ event: "friends", friends: [ann, ben] })
        }
        function init() { root.Window.window.requestActivate(); wait(50); root.sent = []; root.spoken = []; core.event({ event: "call", incoming: null, active: null }) }
        // everything drawn under an item, menus included
        function find(item, test) {
            if (!item) return null
            if (item.visible !== false && test(item)) return item
            for (const child of item.children ?? []) { const hit = find(child, test); if (hit) return hit }
            return null
        }
        function word(text) {
            const top = root.Window.window.contentItem
            return find(top, i => i.text === text && i.width > 0)
        }
        function picture(name) {
            if (root.pictures === "") return
            wait(200)
            grabImage(root).save(root.pictures + "/" + name + ".png")
        }
        function press(text, button) {
            let item = null
            tryVerify(() => !!(item = word(text)), 1500, "no “" + text + "” on the screen")
            wait(60)       // a menu just opened takes its place
            mouseClick(item, 4, item.height / 2, button ?? Qt.LeftButton)
        }
        function call(channel, others, phase) {
            return { event: "call", incoming: null, active: { channel: channel, guild: null, phase: phase ?? "Connected", muted: false, deafened: false,
                camera: false, error: null, participants: [{ user: "1" }].concat(others.map(u => ({ user: u }))) }, speaking: [] }
        }

        function test_lists() {
            page.setSource("../qml/ContactsView.qml", { store: store })
            wait(100)
            store.prefs.contactsGrid = false
            wait(100)
            press("Ben", Qt.RightButton)
            picture("contact-menu")
            press("Add to List…")
            press("New List…")
            wait(300)
            picture("new-list")
            keyClick("W"); keyClick("o"); keyClick("r"); keyClick("k"); keyClick(Qt.Key_Return)
            compare(store.lists.length, 1)
            compare(store.lists[0].name, "Work")
            picture("list")
            compare(page.item.people.map(p => p.name).join(), "Ben")
            compare(JSON.parse(store.prefs.contactLists)[0].members[0], "12")
            wait(300)
            press("Work", Qt.RightButton)
            press("Delete…")
            wait(300)
            press("Delete")
            compare(store.lists.length, 0)
            tryCompare(page.item, "show", "all")
            wait(300)
            // many lists: those that don't fit go under »
            for (let i = 0; i < 14; i++) store.addList("A longer list " + i, [])
            wait(50)
            press("»")
            press("A longer list 13")
            compare(page.item.show, "list:13")
            store.keepLists([])
            tryCompare(page.item, "show", "all")
        }
        function test_person_menu() {
            store.open("102")
            page.setSource("../qml/ConversationView.qml", { store: store })
            wait(100)
            page.item.showPeople = true
            wait(100)
            press("Cat")
            picture("person-menu")
            verify(word("Add to Contacts"))
            press("Instant Message")
            compare(root.sent.filter(c => c.cmd === "open_dm").length, 1)
            press("Ann")
            verify(!word("Add to Contacts"))
            press("Instant Message")
            compare(store.openChannel, "101")
        }
        function test_video_call() {
            store.open("101")
            page.setSource("../qml/ConversationView.qml", { store: store })
            wait(100)
            const item = page.item
            mouseClick(item, item.width - 20, 38)
            picture("call-menu")
            press("Video Call")
            compare(root.sent.filter(c => c.cmd === "call").length, 1)
            core.event(call("101", [], "Connecting"))
            compare(root.sent.filter(c => c.cmd === "camera").length, 0)
            core.event(call("101", ["11"]))
            compare(root.sent.filter(c => c.cmd === "camera" && c.on).length, 1)
        }
        function test_remote_hangup() {
            store.changeEvent("remoteHangUp", { speak: true })
            core.event(ringingCall("101"))
            tryCompare(store, "ringing", "Outgoing Call")
            core.event(call("101", ["11"]))
            compare(store.ringing, "")
            core.event(call("101", []))
            compare(root.spoken.join(), "Ann has hung up.")
            compare(store.ringing, "")
        }
        // someone leaves a group call that goes on
        function test_group_leave() {
            store.changeEvent("remoteHangUp", { speak: true })
            const sound = store.parts[0]
            sound.source = ""
            core.event(call("102", ["11", "12", "13"]))
            compare(root.spoken.length, 0)
            core.event(call("102", ["11", "13"]))
            compare(root.spoken.join(), "Ben has hung up.")
            verify(sound.source.toString().endsWith("Remote%20Hangup.ogg") || sound.source.toString().endsWith("Remote Hangup.ogg"), sound.source)
            core.event(call("102", ["11", "13"]))          // nothing changed
            core.event(call("102", ["11", "12", "13"]))    // back again
            compare(root.spoken.length, 1)
            const lost = call("102", [], "Failed")         // the connection lost: nobody hung up
            lost.active.participants = []; lost.active.error = "lost"
            core.event(lost)
            compare(root.spoken.length, 1)
            // a server's voice channel, down to the last one there
            const channel = others => { const c = call("601", others); c.active.guild = "500"; return c }
            core.event(channel(["12"]))                    // another call, not people leaving
            compare(root.spoken.length, 1)
            core.event(channel([]))
            compare(root.spoken.length, 2)
        }
        function ringingCall(channel) { const c = call(channel, [], "Waiting"); c.active.ringing = true; return c }
        // the sound something plays, "" for none
        function heard(what) {
            const sound = store.parts[0]
            sound.stop(); sound.source = ""
            what()
            return decodeURIComponent(sound.source.toString()).split("/").pop().replace(".ogg", "")
        }
        // Skype's dialling tones while it connects; the ring only while Discord rings them
        function test_ringback() {
            compare(heard(() => core.event(call("101", [], "Connecting"))), "Touch Tone Dial Up")
            compare(store.ringing, "")
            core.event(ringingCall("101"))
            compare(store.ringing, "")                      // the tones first
            tryCompare(store, "ringing", "Outgoing Call", 2500)
            core.event(call("101", [], "Waiting"))          // nobody took it, Discord stopped ringing
            compare(store.ringing, "")
            core.event({ event: "call", incoming: null, active: null })
            // hung up before the ring's turn came
            core.event(ringingCall("101"))
            core.event({ event: "call", incoming: null, active: null })
            wait(1600)
            compare(store.ringing, "")
            // answering someone's call: neither, though the list of people comes later
            core.event({ event: "call", incoming: "101", active: null })
            compare(store.ringing, "Incoming Call")
            compare(heard(() => core.event(call("101", [], "Connecting"))), "")
            compare(store.ringing, "")
        }
        function test_call_waiting() {
            core.event(call("101", ["11"]))
            const second = call("101", ["11"]); second.incoming = "102"
            core.event(second)
            compare(store.ringing, "Call Waiting")
            compare(store.ring.loops, MediaPlayer.Infinite)
            core.event(call("101", ["11"]))
            compare(store.ringing, "")
        }
        function test_requests() {
            const people = who => ({ event: "people", conversations: store.conversations, requests: who.map(u => ({ user: u, incoming: true })) })
            store.requests = []; store.requestsKnown = false
            compare(heard(() => core.event(people([cat]))), "")                 // there before signing in
            compare(heard(() => core.event(people([cat, ben]))), "Authorisation Request Received")
            compare(heard(() => core.event(people([ben]))), "")
            compare(heard(() => core.event(people([cat]))), "Authorisation Request Received")
            core.event(people([]))
        }
        function test_first_message() {
            let n = 0
            const from = (channel, extra) => core.event({ event: "message", message: Object.assign({ id: "f" + channel + (n++), channel: channel, author: ann, text: "x", time: Date.now(), attachments: [] }, extra ?? {}) })
            store.rung = ({})
            store.open("101")
            compare(heard(() => from("101")), "First Message Received")
            compare(heard(() => from("101")), "Message Received")
            compare(heard(() => from("699", { mentions: ["1"] })), "First Message Received")
            compare(heard(() => from("699", { mentions: ["1"] })), "Message Received")
        }
        function test_sounds_off() {
            compare(heard(() => core.event({ event: "call_failed", message: "" })), "Call Error 1")
            compare(heard(() => core.event({ event: "action_failed", message: "" })), "Call Error 1")
            compare(heard(() => core.event({ event: "joined", ok: true })), "")
            compare(heard(() => core.event({ event: "send_result", channel: "101", nonce: "z", ok: false })), "")
            store.prefs.soundCalls = false; store.prefs.soundMessages = false
            compare(heard(() => core.event({ event: "call_failed", message: "" })), "")
            compare(heard(() => core.event({ event: "action_failed", message: "" })), "")
            store.prefs.soundCalls = true; store.prefs.soundMessages = true
            compare(store.goodbye(), "Logout")
            store.changeEvent("signOut", { play: false })
            compare(store.goodbye(), "")
            store.eventChanges = ({})
        }
        function test_phone_hold() {
            const turn = state => heard(() => { phone.btCall = { state: state, number: "123456789", name: "Mum" } })
            turn("active")
            compare(turn("held"), "Hold Call")
            compare(turn("active"), "Resume Call")
            compare(turn("active"), "")
            turn("")
        }
        // Do Not Disturb: nothing about calls and messages from others; what you do yourself still sounds
        function test_do_not_disturb() {
            let n = 0
            const from = () => core.event({ event: "message", message: { id: "dnd" + (n++), channel: "101", author: ann, text: "x", time: Date.now(), attachments: [] } })
            store.page = "home"
            store.changeEvent("firstMessage", { speak: true }); store.changeEvent("message", { speak: true })
            core.event({ event: "own_presence", status: "dnd", mood: "" })
            const unread = store.unread["101"] ?? 0
            compare(heard(from), "")
            compare(root.spoken.length, 0)
            compare(store.unread["101"], unread + 1)          // still counted
            core.event({ event: "call", incoming: "101", active: null })
            compare(store.ringing, "")
            compare(store.incomingChannel, "101")             // Answer in the Call menu still works
            compare(heard(() => store.happened("messageSent")), "Message Sent")
            // out of it while it still rings
            core.event({ event: "own_presence", status: "online", mood: "" })
            compare(store.ringing, "Incoming Call")
            core.event({ event: "own_presence", status: "dnd", mood: "" })
            compare(store.ringing, "")
            core.event({ event: "own_presence", status: "online", mood: "" })
            core.event({ event: "call", incoming: null, active: null })
            verify(heard(from) !== "")
            store.eventChanges = ({})
        }
        function test_deafen() {
            const last = () => root.sent.filter(c => c.cmd === "mute").pop()
            const now = (muted, deafened) => { const c = call("102", ["11", "12"]); c.active.muted = muted; c.active.deafened = deafened
                c.active.participants[1].muted = true; c.active.participants[2].deafened = true; core.event(c) }
            now(false, false)
            store.setDeafened(true)
            compare(last().deafened, true); compare(last().muted, false)
            now(false, true)
            store.setMuted(true)                              // another go at the microphone keeps the sound off
            compare(last().deafened, true); compare(last().muted, true)
            now(true, true)
            store.setMuted(false)                             // talking again: hearing again
            compare(last().deafened, false); compare(last().muted, false)
            now(true, true)
            store.setDeafened(false)                          // the microphone stays as it was
            compare(last().deafened, false); compare(last().muted, true)
            now(false, true)
            page.setSource("../qml/CallView.qml", { store: store })
            wait(200)
            verify(find(page.item, i => i.objectName === "tileMuted"))
            verify(find(page.item, i => i.objectName === "tileDeafened"))
            compare(store.micOff, true)
            picture("deafened")
            now(false, false); picture("hearing")
            page.setSource("")
        }
        function test_details() {
            const made = Qt.createComponent("../qml/PreferencesWindow.qml")
            verify(made.status === Component.Ready, made.errorString())
            const prefs = made.createObject(root, { store: store, tab: "details" })
            prefs.show(); prefs.requestActivate()
            const at = text => {
                let item = null
                tryVerify(() => !!(item = find(prefs.contentItem, i => i.text === text && i.width > 0)), 1500, "no “" + text + "”")
                wait(60)
                mouseClick(item, 4, item.height / 2)
            }
            wait(200)
            at("When I Sign In")
            at("Message Sent")
            at("Speak text:")
            compare(store.eventState("messageSent").speak, true)
            at("Play sound:")
            compare(store.eventSound("messageSent"), "")
            compare(JSON.parse(store.prefs.eventSettings).messageSent.play, false)
            at("Play sound:")
            at("Message Sent")          // the event's pop-up
            at("Outgoing Call")
            at("Repeat")
            compare(store.eventState("outgoingCall").repeat, false)
            prefs.destroy()
            store.eventChanges = ({})
        }
        function server() {
            core.event({ event: "servers", servers: [{ id: "500", name: "Lab", icon: null, categories: [{ id: "", name: "", channels: [
                { id: "601", name: "general", kind: 0 }, { id: "611", name: "help", kind: 15 }] }] }] })
            core.event({ event: "threads", parents: { "601": [{ id: "900", name: "Icons", kind: 11, joined: true, count: 3, last_time: 1 }] } })
        }
        function test_threads() {
            server()
            page.setSource("../qml/ConversationView.qml", { store: store })
            store.open("601")
            core.event({ event: "history", channel: "601", older: false, messages: [
                { id: "900", channel: "601", author: ann, text: "New icons", time: Date.now(), kind: 0, attachments: [] },
                { id: "899", channel: "601", author: ben, text: "Look at the belt", time: Date.now(), kind: 0, attachments: [] }] })
            wait(200)
            // the message a thread hangs off leads to it
            press("Icons  ·  3 messages  ›")
            compare(store.openChannel, "900")
            compare(store.title(store.conversation("900")), "Icons")
            compare(store.conversation("900").parent.name, "general")
            // a new one from a message: named, asked for, opened when it is made
            store.open("601")
            wait(200)
            // (a message's words are in an editor: its menu comes up by the right button there)
            const words = find(root.Window.window.contentItem, i => i.length > 0 && typeof i.getText === "function" && i.getText(0, i.length) === "Look at the belt")
            verify(words)
            mouseClick(words, 10, 8, Qt.RightButton)
            press("Start Thread…")
            wait(300)
            keyClick(Qt.Key_Return)
            const asked = root.sent.find(c => c.cmd === "new_thread")
            compare(asked.name, "Look at the belt")
            compare(asked.message, "899")
            core.event({ event: "thread_created", parent: "601", id: "899", name: "Look at the belt" })
            compare(store.openChannel, "899")
            compare(store.title(store.conversation("899")), "Look at the belt")
        }
        function test_forum() {
            server()
            page.setSource("../qml/ConversationView.qml", { store: store })
            store.open("611")
            compare(root.sent.filter(c => c.cmd === "history" && c.channel === "611").length, 0)
            compare(root.sent.filter(c => c.cmd === "forum").length, 1)
            const post = (id, name) => ({ id: id, name: name, tags: ["Guide"], author: "Ann", text: "hello", count: 2, last_time: Date.now(), picture: null })
            const forum = posts => ({ event: "forum", channel: "611", loading: false, more: true, error: null, can_post: true, needs_tag: true,
                tags: [{ id: "1", name: "Question" }], posts: posts })
            core.event(forum([post("910", "First"), post("911", "Second")]))
            wait(100)
            verify(word("First").mapToItem(null, 0, 0).y < word("Second").mapToItem(null, 0, 0).y)
            core.event(forum([post("911", "Second"), post("910", "First")]))
            wait(100)
            verify(word("First").mapToItem(null, 0, 0).y > word("Second").mapToItem(null, 0, 0).y)
            press("Show More")
            verify(root.sent.some(c => c.cmd === "forum" && c.more))
            press("New Post")
            wait(200)
            for (const k of "Belt") keyClick(k)
            keyClick(Qt.Key_Tab)
            for (const k of "gone") keyClick(k)
            press("Post")
            compare(root.sent.filter(c => c.cmd === "new_post").length, 0)      // a tag is needed
            press("Question")
            press("Post")
            const asked = root.sent.find(c => c.cmd === "new_post")
            compare(asked.title + "|" + asked.text + "|" + asked.tags.join(), "Belt|gone|1")
            // refused: what was written stays; then made
            core.event({ event: "thread_created", parent: "611", error: "Slow down" })
            verify(word("Slow down"))
            press("Post")
            core.event({ event: "thread_created", parent: "611", id: "912", name: "Belt" })
            compare(store.openChannel, "912")
        }
        function test_late_preview() {
            store.open("101")
            core.event({ event: "message", message: { id: "x1", channel: "101", author: ann, text: "https://example.com", time: Date.now(), kind: 0, attachments: [] } })
            store.messages["101"] = store.messages["101"] ?? []
            core.event({ event: "message_update", channel: "101", id: "x1", embeds: [{ title: "Example" }], edited: false })
            const m = store.messages["101"].find(m => m.id === "x1")
            compare(m.embeds[0].title, "Example")
            verify(!m.edited)
        }
        function test_presence() {
            store.prefs.soundAvailability = true
            store.changeEvent("available", { speak: true })
            store.readySince = Date.now()
            core.event({ event: "presence", updates: [{ user: "11", status: "online" }] })
            compare(root.spoken.length, 0)
            store.readySince = 0
            core.event({ event: "presence", updates: [{ user: "12", status: "idle" }] })
            compare(root.spoken.join(), "Ben is available.")
            compare(store.eventSound("available"), "Contact Available")
            store.prefs.soundAvailability = false
            compare(store.eventSound("available"), "")
        }
        function test_message_events() {
            store.page = "home"
            store.unread = ({})
            store.changeEvent("firstMessage", { speak: true, says: "First from @" })
            store.changeEvent("message", { speak: true, says: "More from @" })
            for (const n of ["1", "2"])
                core.event({ event: "message", message: { id: "m" + n, channel: "101", author: ann, text: "hi", time: Date.now(), kind: 0, attachments: [] } })
            compare(root.spoken.join(), "First from Ann,More from Ann")
        }
    }
}
