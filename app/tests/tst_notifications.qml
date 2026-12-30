// Notifications: what rings, pops up and counts, and what doesn't, against a core made of a signal:
//   qmltestrunner -input app/tests/tst_notifications.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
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
    property var notified: []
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
        function notify(title, body, icon) { root.notified.push(title + ": " + body) }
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
        name: "Notifications"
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
        function init() {
            root.Window.window.requestActivate(); wait(50)
            core.event({ event: "call", incoming: null, active: null })
            core.event({ event: "unread", channels: {} })
            store.prefs.notifyVisual = true; store.prefs.notifyUsing = "center"; store.prefs.stopWhileSharing = true
            store.prefs.autoAnswer = false; store.prefs.incomingPanel = true
            store.prefs.eventSettings = "{}"; store.eventChanges = ({})
            store.prefs.soundCalls = true; store.prefs.soundMessages = true; store.prefs.soundAvailability = false
            store.page = "home"; store.rung = ({})
            root.sent = []; root.spoken = []; root.notified = []
        }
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

        // the sound something plays, "" for none
        function heard(what) {
            const sound = store.parts[0]
            sound.stop(); sound.source = ""
            what()
            return decodeURIComponent(sound.source.toString()).split("/").pop().replace(".ogg", "")
        }
        property int count: 0
        function from(channel, extra) {
            core.event({ event: "message", message: Object.assign({ id: String(++count), channel: channel, author: ann, text: "hello",
                time: Date.now(), kind: 0, attachments: [] }, extra ?? {}) })
        }
        function windowOf(type) { return store.parts.find(p => p.toString().startsWith(type)) }
        function server() {
            core.event({ event: "servers", servers: [{ id: "500", name: "Lab", icon: null, categories: [{ id: "", name: "", channels: [
                { id: "601", name: "general", kind: 0 }] }] }] })
        }
        function share(on) {
            const report = call("101", ["11"])
            report.sharing = on
            core.event(report)
        }

        // your screen shared: no pop-ups about others; sounds go on, and so do your own failures
        function test_sharing() {
            share(true)
            store.page = "home"
            verify(heard(() => from("102")) !== "")
            compare(root.notified.length, 0)
            compare(store.unread["102"], 1)
            store.prefs.notifyUsing = "builtin"
            from("102")
            const popup = windowOf("NotificationPopup")
            verify(!popup.visible)
            core.event({ event: "send_result", channel: "102", nonce: "z", ok: false, error: "no" })
            compare(root.notified.length, 1)
            // turned off in Preferences: they come
            store.prefs.stopWhileSharing = false
            from("102")
            verify(popup.visible)
            // one that's up goes as sharing starts
            store.prefs.stopWhileSharing = true
            verify(!popup.visible)
            share(false)
            from("102")
            verify(popup.visible)
            popup.visible = false
        }
        // quiet, says the core: nothing heard or shown; the count is Discord's
        function test_quiet() {
            store.changeEvent("firstMessage", { speak: true }); store.changeEvent("message", { speak: true })
            compare(heard(() => from("101", { quiet: true })), "")
            compare(root.notified.length, 0)
            compare(root.spoken.length, 0)
            core.event({ event: "unread", channels: { "101": [true, 4, 0, true] } })
            compare(store.unread["101"] ?? 0, 0)
            compare(store.badge, 0)
            // named in it
            core.event({ event: "unread", channels: { "101": [true, 5, 1, true] } })
            compare(store.unread["101"], 1)
            compare(store.badge, 1)
            // the mute ran out, or was taken off on the phone
            core.event({ event: "unread", channels: { "101": [true, 5, 1, false] } })
            compare(store.unread["101"], 5)
            verify(heard(() => from("101", { quiet: false })) !== "")
            compare(root.notified.length, 1)
        }
        // Notification Settings made here for a server's channel say more than Discord's level for it,
        // but not for a private conversation muted in Discord, nor for someone blocked
        function test_quiet_but_asked() {
            server()
            compare(heard(() => from("601", { quiet: true })), "")
            store.setNotifyRule("601", { when: "all" })
            verify(heard(() => from("601", { quiet: true })) !== "")
            store.setNotifyRule("601", { when: "mentions", words: "lunch" })
            compare(heard(() => from("601", { quiet: true, named: false })), "")
            verify(heard(() => from("601", { quiet: true, named: false, text: "Lunch?" })) !== "")
            store.setNotifyRule("601", { when: "all" })
            core.event({ event: "friends", friends: [], blocked: [ann] })
            compare(heard(() => from("601", { quiet: true })), "")
            core.event({ event: "friends", friends: [], blocked: [] })
            store.setNotifyRule("101", { when: "all", read: true })
            compare(heard(() => from("101", { quiet: true })), "")
            store.notifyRules = ({}); store.prefs.notifyRules = "{}"
        }
        // marked as unread by hand: the open conversation keeps its count, also when the window comes back
        function test_kept_unread() {
            store.open("101")
            store.keptUnread = "101"
            root.sent = []
            core.event({ event: "unread", channels: { "101": [true, 1, 0] } })
            compare(store.unread["101"], 1)
            verify(!root.sent.some(c => c.cmd === "read"))
            store.open("101")
            compare(store.unread["101"] ?? 0, 0)
            verify(root.sent.some(c => c.cmd === "read"))
        }
        function test_quiet_server() {
            server()
            compare(heard(() => from("601", { mentions: ["1"], quiet: true, named: true })), "")
            // "suppress @everyone", and a role of yours
            compare(heard(() => from("601", { mention_everyone: true, quiet: false, named: false })), "")
            compare(root.notified.length, 0)
            verify(heard(() => from("601", { mention_roles: ["7"], quiet: false, named: true })) !== "")
            compare(root.notified.length, 1)
            core.event({ event: "unread", channels: { "601": [true, 9, 0, true] } })
            compare(store.discordUnread["601"][0], false)       // not lit in the sidebar
            compare(store.badge, 0)
            core.event({ event: "unread", channels: { "601": [true, 9, 2, true] } })
            compare(store.badge, 2)
        }
        // a core that says nothing of it: as before
        function test_older_core() {
            server()
            verify(heard(() => from("101")) !== "")
            verify(heard(() => from("601", { mentions: ["1"] })) !== "")
            compare(root.notified.length, 2)
            core.event({ event: "unread", channels: { "101": [true, 2, 0], "601": [true, 5, 1] } })
            compare(store.badge, 3)
            core.event({ event: "call", incoming: "101", active: null })
            compare(store.ringing, "Incoming Call")
        }
        // a call from a muted conversation: its panel, without the ring, and never answered by itself
        function test_quiet_call() {
            store.prefs.autoAnswer = true
            core.event({ event: "call", incoming: "101", incoming_quiet: true, active: null })
            compare(store.ringing, "")
            compare(windowOf("IncomingCallPanel").call.name, "Ann")
            verify(!store.autoAnswer.running)
            core.event({ event: "call", incoming: "101", incoming_quiet: false, active: null })
            compare(store.ringing, "Incoming Call")
            verify(store.autoAnswer.running)
        }
        // left open behind other windows, a conversation counts and isn't read; in front it is
        function test_behind() {
            store.open("101")
            root.sent = []
            const main = windowOf("MainWindow")
            verify(!main.active)
            const reads = () => root.sent.filter(c => c.cmd === "read").length
            from("101")
            core.event({ event: "unread", channels: { "101": [true, 1, 1] } })
            compare(store.unread["101"], 1)
            compare(root.notified.length, 1)
            compare(reads(), 0)
            main.requestActivate()
            tryVerify(() => main.active)
            compare(store.unread["101"] ?? 0, 0)
            compare(reads(), 1)
            core.event({ event: "unread", channels: {} })
            // looking at it: no pop-up, and read though the count is reported after the message
            from("101")
            core.event({ event: "unread", channels: { "101": [true, 1, 1] } })
            compare(root.notified.length, 1)
            compare(store.unread["101"] ?? 0, 0)
            compare(reads(), 2)
        }
        // Discord writes a message for a call as it rings; and no pop-up is without words
        function test_call_message() {
            core.event({ event: "call", incoming: "101", active: null })
            compare(heard(() => from("101", { kind: 3, text: "" })), "")
            compare(root.notified.length, 0)
            compare(store.unread["101"], 1)
            from("102", { kind: 6, text: "", system: "Ann pinned a message" })
            from("102", { text: "", stickers: [{ id: "1", name: "Wave" }] })
            compare(root.notified.join("; "), "Ann in Trip: Ann pinned a message; Ann in Trip: Sent a sticker")
        }
        // edits, your own from another device, and a connection made anew are no news
        function test_no_news() {
            from("101")
            root.notified = []
            compare(heard(() => core.event({ event: "message_update", channel: "101", id: String(count), text: "hello!", edited: true })), "")
            compare(heard(() => from("101", { author: me })), "")
            compare(root.notified.length, 0)
            const again = { event: "ready", user: me, servers: [], conversations: store.conversations }
            compare(heard(() => core.event(again)), "")
        }
        function test_kinds() {
            compare(store.soundsOf("soundMessages"), Qt.Checked)
            store.changeEvent("messageSent", { play: false })
            compare(store.soundsOf("soundMessages"), Qt.PartiallyChecked)
            store.setSounds("soundMessages", true)
            compare(store.soundsOf("soundMessages"), Qt.Checked)
            compare(store.eventSound("messageSent"), "Message Sent")
            store.setSounds("soundMessages", false)
            compare(store.soundsOf("soundMessages"), Qt.Unchecked)
            compare(store.eventSound("message"), "")
            compare(store.eventState("message").play, false)     // Details says so too
            // one turned on in Details
            store.changeEvent("message", { play: true })
            compare(store.soundsOf("soundMessages"), Qt.PartiallyChecked)
            compare(store.eventSound("message"), "Message Received")
            compare(store.eventSound("firstMessage"), "")
        }
        function test_overview() {
            const made = Qt.createComponent("../qml/PreferencesWindow.qml")
            verify(made.status === Component.Ready, made.errorString())
            const prefs = made.createObject(root, { store: store })
            store.prefs.notifyUsing = "builtin"
            store.prefs.soundAvailability = true
            store.changeEvent("unavailable", { play: false })
            prefs.show(); prefs.requestActivate()
            wait(200)
            const shot = name => { if (root.pictures !== "") { wait(200); grabImage(prefs.contentItem).save(root.pictures + "/" + name + ".png") } }
            shot("overview")
            const at = text => {
                const item = find(prefs.contentItem, i => i.text === text && i.width > 0)
                verify(item, text)
                mouseClick(item, 4, item.height / 2)
            }
            at("Play sounds related to contact availability")
            compare(store.soundsOf("soundAvailability"), Qt.Checked)
            at("Play sounds related to contact availability")
            compare(store.soundsOf("soundAvailability"), Qt.Unchecked)
            at("Stop notifications while recording or sharing screens")
            compare(store.prefs.stopWhileSharing, false)
            at("Details")
            shot("details")
            prefs.destroy()
        }
    }
}
