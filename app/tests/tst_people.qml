// The store, its contacts, menus and event settings, against a core made of a signal:
//   qmltestrunner -input app/tests/tst_people.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
import QtQuick
import QtTest
import "../qml"

Item {
    id: root
    width: 850; height: 600
    readonly property bool webChat: false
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
            core.event(call("101", []))
            compare(store.ringing, "Outgoing Call")
            core.event(call("101", ["11"]))
            compare(store.ringing, "")
            core.event(call("101", []))
            compare(root.spoken.join(), "Ann has hung up.")
            compare(store.ringing, "")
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
            store.changeEvent("firstMessage", { speak: true, says: "First from @" })
            store.changeEvent("message", { speak: true, says: "More from @" })
            for (const n of ["1", "2"])
                core.event({ event: "message", message: { id: "m" + n, channel: "101", author: ann, text: "hi", time: Date.now(), kind: 0, attachments: [] } })
            compare(root.spoken.join(), "First from Ann,More from Ann")
        }
    }
}
