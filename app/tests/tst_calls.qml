// Calls: people's volumes, a second call, the marks, the buttons and the pictures' places, against a core made of a signal:
//   qmltestrunner -input app/tests/tst_calls.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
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
        property var asked: []
        function hangUp() { asked.push("hangUp") }
        function answer() { asked.push("answer") }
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
        name: "Calls"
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
        function init() { root.Window.window.requestActivate(); wait(50); root.sent = []; root.spoken = []; phone.asked = []; store.prefs.userVolumes = "{}"; core.event({ event: "call", incoming: null, active: null }) }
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

        // a call as the new core reports it: volumes, and that it can switch calls
        function richCall(channel, others, change) {
            const c = call(channel, others)
            c.switches = true
            c.active.participants.forEach(p => { p.volume = 100; p.silenced = false; Object.assign(p, (change ?? {})[p.user] ?? {}) })
            return c
        }
        function stage(width, height, more) {
            page.setSource("")
            page.setSource("../qml/CallView.qml", Object.assign({ store: store }, more ?? {}))
            page.anchors.fill = undefined; page.width = width; page.height = height
            wait(150)
            return page.item
        }
        function named(name) { return find(root.Window.window.contentItem, i => i.objectName === name && i.width > 0) }
        function texts() { const all = []; find(root.Window.window.contentItem, i => { if (i.text) all.push(i.text); return false }); return all }
        function cleanup() { page.setSource("") }

        function test_volume() {
            core.event(richCall("102", ["11", "12"], { "12": { volume: 60 } }))
            stage(659, 599)
            press("Ann")
            picture("volume-menu")
            press("Volume…")
            const dots = () => named("volumeDots")
            tryVerify(() => !!dots())
            picture("volume")
            mouseClick(dots(), 13 + 80, 13)
            const last = () => root.sent.filter(c => c.cmd === "user_volume").pop()
            compare(JSON.stringify(last()), JSON.stringify({ cmd: "user_volume", user: "11", percent: 200, muted: false }))
            mouseClick(dots(), 13 + 40, 13)                  // the middle dot: as they are
            compare(last().percent, 100)
            compare(store.prefs.userVolumes, "{}")
            mouseClick(dots(), 2, 13)
            compare(last().percent, 0)
            mouseClick(named("volumeIcon"), 40, 40)
            compare(last().muted, true)
            compare(JSON.parse(store.prefs.userVolumes)["11"].join(), "0,true")
            // remembered: told to the core again at the next sign-in
            root.sent = []
            store.applyVolumes()
            compare(JSON.stringify(root.sent[0]), JSON.stringify({ cmd: "user_volume", user: "11", percent: 0, muted: true }))
            // gone with the person
            core.event(richCall("102", ["12"]))
            tryVerify(() => !dots())
        }
        function test_volume_single() {
            core.event(richCall("101", ["11"], { "11": { silenced: true, volume: 40 } }))
            stage(659, 599)
            const name = word("Ann")
            mouseClick(name, name.width / 2, 10)
            press("Mute for Me")
            compare(JSON.stringify(root.sent.pop()), JSON.stringify({ cmd: "user_volume", user: "11", percent: 40, muted: false }))
        }
        function test_volume_unknown() {
            core.event(call("102", ["11", "12"]))            // the core of before
            stage(659, 599)
            press("Ann")
            tryVerify(() => !!word("Show Profile"))
            verify(!word("Volume…")); verify(!word("Mute for Me"))
            compare(store.volumeOf("11"), null)
            compare(store.volumeOf("1"), null)
        }
        function panelOf() { for (const w of Array.from(store.parts)) if (w && w.phoneCall !== undefined) return w; return null }
        function test_second_call() {
            store.prefs.soundCalls = true
            core.event(richCall("101", ["11"]))
            const both = richCall("101", ["11"]); both.incoming = "102"
            core.event(both)
            compare(store.ringing, "Call Waiting")
            const panel = panelOf()
            verify(panel)
            compare(panel.call.channel, "102")
            verify(find(panel.contentItem, i => i.objectName === "endsFirst" && i.visible))
            if (root.pictures !== "") { wait(200); grabImage(panel.contentItem).save(root.pictures + "/second-call.png") }
            store.answer()
            compare(JSON.stringify(root.sent), JSON.stringify([{ cmd: "answer", channel: "102" }]))
            compare(panel.call, null)
            compare(store.ringing, "")
            core.event(both)                                 // a word spoken meanwhile
            compare(store.ringing, "")
            core.event({ event: "call", incoming: "102", active: null, switches: true })
            compare(store.activeCall, null)
            compare(store.ringing, "")                       // it doesn't ring again on its way
            compare(panel.call, null)
            core.event(richCall("102", ["11", "12"]))
            compare(store.activeCall.channel, "102")
            compare(store.page, "call"); compare(store.openChannel, "102")
            compare(store.answering, "")
        }
        function test_second_call_given_up() {
            const both = richCall("101", ["11"]); both.incoming = "102"
            core.event(both)
            store.answer()
            core.event({ event: "call_failed", message: "x" })
            compare(store.answering, "")
            core.event(both)
            compare(panelOf().call.channel, "102")
            store.decline()
            compare(root.sent.pop().cmd, "decline")
        }
        function test_second_call_old_core() {
            const both = call("101", ["11"]); both.incoming = "102"
            store.coreSwitches = false
            core.event(both)
            compare(store.canAnswer, false)
            compare(panelOf().call, null)
            store.answer()
            compare(root.sent.length, 0)
        }
        // one report from call to call: the first one's end is noted, the time starts anew
        function test_switch_at_once() {
            core.event(richCall("101", ["11"]))
            store.callStarted = Date.now() - 60000
            core.event(richCall("102", ["11", "12"]))
            verify(Date.now() - store.callStarted < 5000)
            verify(store.messages["101"].some(m => m.localKind === "callEnded" && m.seconds === 60))
        }
        function test_call_during_phone_call() {
            phone.btCall = { state: "active", number: "123456789", name: "Mum" }
            stage(659, 599)
            verify(!named("cameraButton")); verify(!named("shareButton")); verify(!named("micButton"))
            verify(!named("holdOverlay"))
            phone.btCall = { state: "held", number: "123456789", name: "Mum" }
            tryVerify(() => !!named("holdOverlay"))
            picture("hold")
            core.event({ event: "call", incoming: "102", active: null })
            compare(panelOf().call.channel, "102")
            store.answer()
            compare(phone.asked.join(), "hangUp")
            compare(root.sent.pop().channel, "102")
            core.event(richCall("102", ["11"]))
            phone.btCall = { state: "" }
            compare(store.activeCall.channel, "102")
        }
        function test_phone_rings_during_call() {
            core.event(richCall("101", ["11"]))
            phone.btCall = { state: "incoming", number: "123456789", name: "Mum" }
            core.event(richCall("101", ["11"]))              // the report of a word spoken
            const panel = panelOf()
            compare(panel.call.name, "Mum")
            compare(store.ringing, "Incoming Call")
            panel.answer(panel.call, false)
            compare(root.sent.pop().cmd, "hang_up")
            compare(phone.asked.join(), "answer")
            core.event({ event: "call", incoming: null, active: null })
            phone.btCall = { state: "active", number: "123456789", name: "Mum" }
            compare(store.activeCall.phone, true)
            phone.btCall = { state: "" }
            compare(store.activeCall, null)
        }
        function test_marks_on_video() {
            core.event(richCall("101", ["11"], { "11": { video: true, muted: true, deafened: true, streaming: true } }))
            store.frames = { "camera-11": store.image("CallBottomgradient"), "self-self": store.image("CallTopgradient") }
            store.activeCall = Object.assign({}, store.activeCall, { camera: true })
            stage(659, 599)
            verify(page.item.bigVideo)
            verify(named("tileMuted")); verify(named("tileDeafened"))
            picture("video-marks")
            press("LIVE ▸ Watch")
            compare(root.sent.pop().user, "11")
            // the small panel
            const mini = Array.from(store.parts).find(w => w && w.wanted !== undefined)
            verify(mini)
            mini.wanted = true
            wait(200)
            verify(find(mini.contentItem, i => i.objectName === "miniMarks"))
            if (root.pictures !== "") grabImage(mini.contentItem).save(root.pictures + "/mini.png")
            mini.wanted = false
        }
        // the camera left of the microphone, the hang-up last
        function test_order() {
            core.event(richCall("101", ["11"]))
            stage(659, 599)
            verify(named("cameraButton").x < named("shareButton").x)
            verify(named("shareButton").x < named("micButton").x)
            picture("single")
        }
        function test_crowd() {
            const crowd = n => Array.from({ length: n }, (_, i) => String(1000 + i))
            for (const n of [2, 3, 4, 5, 6, 7, 10, 13, 25, 60]) for (const compact of [false, true]) {
                core.event(richCall("102", crowd(n)))
                const view = stage(659, compact ? 330 : 599, { compact: compact })
                verify(view.columns * view.rows >= n)
                verify(view.columns * view.tile <= view.width + 1, n + " wide")
                verify(view.stripY >= 0 && view.stripY + view.rows * view.tile <= view.height - 56, n + " high")
                if (n <= 5 && !compact) compare(view.rows, 1)
                if (n === 3 && !compact) { compare(view.tile, 220); compare(view.stripY, 120) }
                if ([3, 5, 7, 13, 25].includes(n)) picture("crowd-" + n + (compact ? "-compact" : ""))
            }
        }
    }
}
