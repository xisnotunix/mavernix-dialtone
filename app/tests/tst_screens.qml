// The contacts as a table, Preferences' Audio/Video and toolbar, the sign-in window:
//   qmltestrunner -input app/tests/tst_screens.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
import QtQuick
import QtTest
import QtMultimedia
import "../qml"

Item {
    id: root
    width: 683; height: 625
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
        name: "Screens"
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
            signedIn()
        }
        function signedIn() {
            core.event({ event: "ready", user: me, servers: [], conversations: [
                { id: "101", kind: "direct", recipients: [ann], last_time: 1 },
                { id: "102", kind: "group", name: "Trip", recipients: [ann, ben, cat], last_time: 1 }] })
            core.event({ event: "friends", friends: [ann, ben] })
        }
        function init() { root.Window.window.requestActivate(); wait(50); root.sent = []; root.spoken = []; core.event({ event: "call", incoming: null, active: null }) }
        function named(name) { return find(root.Window.window.contentItem, i => i.objectName === name) }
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

        function contacts() {
            signedIn()
            page.setSource("../qml/ContactsView.qml", { store: store })
            store.prefs.contactsGrid = false; store.prefs.contactsSort = "name"
            store.keepLists([]); store.favorites = []
            core.event({ event: "presence", updates: [{ user: "11", status: "offline" }, { user: "12", status: "online" }] })
            wait(100)
        }
        function order() { return find(page.item, i => i.rows !== undefined && i.column !== undefined).rows.map(p => p.name.slice(0, 4)).join() }

        function test_table() {
            contacts()
            compare(order(), "Ann,Ben,Echo")
            store.addList("Work", ["12"])
            wait(50)
            verify(word("Work"))
            picture("contacts-list")
            mouseClick(named("sort-name")); compare(order(), "Echo,Ben,Ann")
            mouseClick(named("sort-name")); compare(order(), "Ann,Ben,Echo")
            mouseClick(named("sort-lists")); compare(order(), "Ben,Ann,Echo")
            mouseClick(named("sort-status")); compare(order(), "Ben,Echo,Ann")
            mouseClick(named("sort-status")); compare(order(), "Ann,Ben,Echo")
            compare(store.prefs.contactsSort, "-status")
            mouseClick(named("star-11"))
            verify(store.isFavorite("101"))
            mouseClick(named("sort-star")); compare(order(), "Ann,Ben,Echo")
            mouseClick(named("star-11"))
            verify(!store.isFavorite("101"))
            // no conversation yet, no star to give
            compare(named("star-12"), null)
            press("Ann")
            compare(store.openChannel, "101")
            compare(store.page, "conversation")
            store.keepLists([])
        }
        function test_tabs() {
            contacts()
            store.addList("Work", ["12"])
            wait(50)
            const x = t => word(t).mapToItem(root, 0, 0).x
            verify(find(page.item, i => i.text === "Work").mapToItem(root, 0, 0).x < x("Online"))
            verify(x("Online") < x("All"))
            press("Online"); compare(page.item.show, "online"); compare(order(), "Ben,Echo")
            store.keepLists([])
        }

        function preferences(pane) {
            const made = Qt.createComponent("../qml/PreferencesWindow.qml")
            verify(made.status === Component.Ready, made.errorString())
            const window = made.createObject(root, { store: store, pane: pane })
            window.show(); wait(200)
            return window
        }
        function shot(window, name) {
            if (root.pictures === "") return
            // (a picture of the content leaves the window's own colour out)
            const back = Qt.createQmlObject("import QtQuick; Rectangle { z: -100; anchors.fill: parent }", window.contentItem)
            back.color = window.color
            let done = false
            window.contentItem.grabToImage(r => { r.saveToFile(root.pictures + "/" + name + ".png"); done = true })
            tryVerify(() => done, 3000)
        }
        function under(window, test) { return find(window.contentItem, test) }
        function test_audio_video() {
            // the core of today: no cameras, no meter
            core.event({ event: "audio", inputs: [["m1", "Built-in Microphone"]], outputs: [["s1", "Headphones"]], status: "Audio devices loaded" })
            store.prefs.audioInput = "m1"
            const window = preferences("av")
            verify(root.sent.some(c => c.cmd === "audio" && c.refresh))
            verify(!root.sent.some(c => c.meter))
            compare(under(window, i => i.text === "Camera:"), null)
            compare(under(window, i => i.text === "Audio devices loaded"), null)
            verify(under(window, i => i.text === "Built-in Microphone"))
            shot(window, "prefs-av-old-core")
            core.event({ event: "audio", inputs: [["m1", "Built-in Microphone"]], outputs: [["s1", "Headphones"]], cameras: [], meter: true, status: "" })
            wait(50)
            compare(root.sent.filter(c => c.meter !== undefined).map(c => c.meter).join(), "true")
            verify(under(window, i => i.text === "No Camera"))
            core.event({ event: "audio_level", level: -20 })
            wait(50)
            compare(under(window, i => i.lit !== undefined).lit, 12)
            shot(window, "prefs-av")
            // by hand: a slider for the microphone
            compare(under(window, i => i.text === "Microphone level:"), null)
            mouseClick(under(window, i => i.checked === true && i.text === "Automatically adjust microphone settings"), 5, 9)
            compare(store.prefs.voiceProfile, "Studio")
            verify(under(window, i => i.text === "Microphone level:"))
            shot(window, "prefs-av-manual")
            // another pane, and the microphone is let go
            window.pane = "general"
            compare(root.sent.filter(c => c.meter !== undefined).map(c => c.meter).join(), "true,false")
            compare(store.micLevel, null)
            window.pane = "av"
            compare(root.sent.filter(c => c.meter !== undefined).pop().meter, true)
            window.hide()
            tryVerify(() => root.sent.filter(c => c.meter !== undefined).pop().meter === false)
            store.prefs.voiceProfile = "VoiceIsolation"; store.prefs.audioInput = ""; store.audio = null
            window.destroy()
        }
        function test_toolbar() {
            const window = preferences("notifications")
            window.requestActivate(); wait(100)
            shot(window, "prefs-notifications")
            window.tab = "details"
            wait(50)
            shot(window, "prefs-details")
            window.pane = "general"
            wait(50)
            shot(window, "prefs-general")
            window.destroy()
        }

        function test_sign_in() {
            core.event({ event: "signed_out" })
            store.prefs.autoSignIn = true
            const made = Qt.createComponent("../qml/LoginWindow.qml")
            verify(made.status === Component.Ready, made.errorString())
            const window = made.createObject(root, { store: store })
            window.show(); wait(200)
            const text = t => under(window, i => i.text === t)
            const click = t => { const i = text(t); verify(i, t); mouseClick(i, 4, i.height / 2) }
            shot(window, "sign-in")
            // nothing typed: nothing root.sent
            root.sent = []
            mouseClick(text("Sign in")); compare(root.sent.length, 0)
            const fields = []
            const walk = i => { if (i.echoMode !== undefined && i.accepted && i.focusIn) fields.push(i); for (const c of i.children) walk(c) }
            walk(window.contentItem)
            fields[0].text = "ann@example.com"; fields[1].text = "secret"
            click("Sign in")
            compare(JSON.stringify(root.sent), JSON.stringify([{ cmd: "login", login: "ann@example.com", password: "secret" }]))
            verify(window.busy)
            shot(window, "signing-in")
            click("Sign in"); compare(root.sent.length, 1)
            // a captcha, then a wrong password
            core.event({ event: "captcha" }); wait(50)
            verify(!window.busy)
            shot(window, "sign-in-problem")
            core.event({ event: "login_failed", message: "Login or password is invalid." })
            verify(text("Login or password is invalid."))
            // the QR code
            root.sent = []
            click("QR code")
            compare(root.sent[0].cmd, "qr_start"); compare(store.loginProblem, "")
            const cells = [...Array(29 * 29).keys()].filter(i => (i * 7919 + (i >> 3) * 31) % 5 < 2).map(i => "M" + (i % 29 + 4) + "," + (Math.floor(i / 29) + 4) + "h1v1h-1z").join("")
            core.event({ event: "qr", url: "", svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 37 37"><path d="' + cells + '"/></svg>' })
            wait(300)
            shot(window, "sign-in-qr")
            core.event({ event: "qr_scanned", name: "Ann" })
            verify(text("Scanned by Ann. Confirm on the phone."))
            core.event({ event: "qr_stopped", message: "The code ran out." })
            verify(!window.showingQr)
            click("QR code"); compare(root.sent.filter(c => c.cmd === "qr_start").length, 2)
            click("QR code"); compare(root.sent[root.sent.length - 1].cmd, "qr_stop")
            // the second step
            root.sent = []
            core.event({ event: "mfa", totp: true, sms: true, backup: true })
            wait(100)
            fields[2].text = "123456"
            shot(window, "sign-in-code")
            click("Verify"); compare(root.sent[0].method, "totp"); compare(root.sent[0].code, "123456")
            core.event({ event: "login_failed", message: "Wrong code." })
            click("Send me an SMS instead"); compare(root.sent[1].cmd, "sms")
            click("Verify"); compare(root.sent[2].method, "sms")
            core.event({ event: "login_failed", message: "Wrong code again." })
            click("Start again"); compare(store.mfa, null)
            // the check box
            click("Sign me in when Dialtone starts")
            compare(store.prefs.autoSignIn, false)
            window.destroy()
        }
        // not signed in by itself: the session is forgotten before the core is asked for it, and at the end
        function test_zz_forgets() {
            // (settings are kept only for a program with a name)
            Qt.application.organization = "Dialtone"; Qt.application.domain = "dialtone.test"
            const made = Qt.createComponent("../qml/Main.qml")
            const first = made.createObject(root)
            first.prefs.autoSignIn = false
            first.prefs.sync()
            root.sent = []
            first.destroy()
            tryVerify(() => root.sent.some(c => c.cmd === "logout"))
            root.sent = []
            const second = made.createObject(root)
            compare(root.sent[0].cmd, "logout")
            second.prefs.autoSignIn = true
            second.prefs.sync()
            root.sent = []
            second.destroy()
            wait(100)
            const third = made.createObject(root)
            verify(!root.sent.some(c => c.cmd === "logout"))
            third.destroy()
        }
    }
}
