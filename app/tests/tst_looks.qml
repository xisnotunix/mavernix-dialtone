// Days and calls in the conversation, the incoming call, search, voice rooms, Home and the profile:
//   qmltestrunner -input app/tests/tst_looks.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
import QtQuick
import QtTest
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
        name: "Looks"
        when: windowShown
        readonly property var ann: ({ id: "11", name: "Ann", username: "ann", avatar: null })
        readonly property var ben: ({ id: "12", name: "Ben", username: "ben", avatar: null })
        readonly property var me: ({ id: "1", name: "Alex", username: "alex", avatar: null })
        function initTestCase() {
            const made = Qt.createComponent("../qml/Main.qml")
            verify(made.status === Component.Ready, made.errorString())
            root.store = made.createObject(root)
            store.prefs.moodTimes = "{}"
            core.event({ event: "ready", user: me, servers: [], conversations: [{ id: "101", kind: "direct", recipients: [ann], last_time: 1 }] })
            core.event({ event: "friends", friends: [ann, ben] })
        }
        function init() { page.source = ""; root.sent = [] }
        function find(item, test) {
            if (!item) return null
            if (item.visible !== false && test(item)) return item
            for (const child of item.children ?? []) { const hit = find(child, test); if (hit) return hit }
            return null
        }
        function all(item, test, into) {
            const found = into ?? []
            if (item.visible === false) return found
            if (test(item)) found.push(item)
            for (const child of item.children ?? []) all(child, test, found)
            return found
        }
        function word(text) { return find(page.item, i => i.text === text && i.width > 0) }
        function picture(name) {
            if (root.pictures === "") return
            wait(250)
            grabImage(root).save(root.pictures + "/" + name + ".png")
        }

        // --- the conversation
        // (noon, so that a test run at midnight changes nothing)
        function noon(back) { const d = new Date(); return new Date(d.getFullYear(), d.getMonth(), d.getDate() - back, 12).getTime() }
        function said(id, author, text, time, more) {
            return Object.assign({ id: String(id), channel: "c", author: author, text: text, time: time, kind: 0, attachments: [] }, more ?? {})
        }
        function talk(list) {
            page.setSource("../qml/NativeChatView.qml", { store: store })
            store.messages = { c: list }
            page.item.channel = "c"
            wait(100)
            return page.item
        }
        function viewOf(chat) { return chat.children.find(c => c.positionViewAtEnd !== undefined) }
        // the days' names in sight, from the top
        function days(chat) {
            return all(viewOf(chat), i => i.objectName === "day").sort((a, b) => a.mapToItem(chat, 0, 0).y - b.mapToItem(chat, 0, 0).y)
                .map(i => i.children.find(c => c.text !== undefined).text)
        }
        function test_days() {
            const old = new Date(2013, 10, 23, 12).getTime()
            const chat = talk([
                said(1, ann, "Call me later?", old),
                said(2, ann, "", old + 60000, { kind: 3 }),
                said(3, me, "", old + 62000, { kind: -1, localKind: "callEnded", seconds: 2 }),
                said(4, ann, "one", noon(1)), said(5, ann, "two", noon(1) + 60000),
                said(6, me, "", noon(0), { kind: 3 }), said(7, me, "", noon(0) + 1000, { kind: -1, localKind: "callEnded", seconds: 40 }),
                said(8, ann, "Hello", noon(0) + 60000)])
            picture("chat-days")
            const view = viewOf(chat)
            compare(view.count, 8, "a day's name is no row")
            compare(days(chat).join(), "23 Nov 2013,Yesterday,Today")
            // a line over a message is there only when no day's name is
            compare([0, 1, 3, 4, 5].map(i => view.itemAtIndex(i).line).join(), "0,1,0,0,0")
            const glyphs = [1, 2, 5, 6].map(i => find(view.itemAtIndex(i), x => /MessageCall/.test(String(x.source))).source.toString().split("/").pop())
            compare(glyphs.join(), "MessageCallIncoming.png,MessageCallEnded.png,MessageCallOutgoing.png,MessageCallEnded.png")
            chat.selectAll()
            compare(chat.selectedText().split("\n").length, 4, "the days aren't copied")
            // the day goes on
            chat.today = chat.dayOf(noon(-1))
            compare(days(chat).join(), "23 Nov 2013," + Qt.locale("en_US").toString(new Date(noon(1)), "d MMM yyyy") + ",Yesterday")
        }
        // one minute apart, but over midnight: named again
        function test_followup() {
            const d = new Date(2020, 4, 5).getTime()
            const chat = talk([said(1, ann, "a", d - 90000), said(2, ann, "b", d - 30000), said(3, ann, "c", d + 30000), said(4, ann, "d", d + 60000)])
            const view = viewOf(chat)
            compare([0, 1, 2, 3].map(i => view.itemAtIndex(i).followup).join(), "false,true,false,true")
            compare(days(chat).join(), "4 May 2020,5 May 2020")
        }
        // a press on a day's name takes the message under it
        function test_press_on_day() {
            const chat = talk([said(1, ann, "first", noon(1)), said(2, ann, "second", noon(0))])
            const row = viewOf(chat).itemAtIndex(1), y = row.mapToItem(chat, 0, 0).y - 15
            mousePress(chat, 100, y); compare(chat.selection.from.mid, "2"); mouseRelease(chat, 100, y)
        }
        function test_older_keeps_place() {
            const list = []; for (let i = 0; i < 60; i++) list.push(said(1000 + i, i % 2 ? ann : me, "line " + i, noon(3 - Math.floor(i / 20))))
            const chat = talk(list), view = viewOf(chat)
            verify(view.atYEnd, "opens at its end")
            const next = list.concat([said(2000, ann, "new", noon(0))])
            store.messages.c = next; store.messageAdded("c", next[60]); wait(80)
            verify(view.atYEnd, "stays at its end")
            // at the very top, where the day's name is
            view.following = false; view.positionViewAtBeginning(); wait(50)
            compare(view.indexAt(10, view.contentY + 1), -1)
            const was = view.itemAtIndex(0).y - view.contentY
            const older = []; for (let i = 0; i < 50; i++) older.push(said(100 + i, ann, "old " + i, noon(i < 25 ? 9 : 3) + i))
            store.messages.c = older.concat(next); store.historyLoaded("c", true); wait(150)
            compare(view.count, 111)
            const now = view.itemAtIndex(chat.rowOf("1000"))
            verify(now !== null, "still in sight")
            fuzzyCompare(now.y - view.contentY, was, 34, "the place is kept")
            view.positionViewAtBeginning(); wait(50)
            compare(days(chat)[0], chat.dayName(chat.dayOf(noon(9))))
            chat.toEnd(); wait(80); verify(view.atYEnd)
        }

        // --- the search field
        function test_search() {
            store.openChannel = "101"
            page.setSource("../qml/TopBar.qml", { store: store })
            verify(word("Search"))
            picture("topbar")
            page.item.searchText = "photos"
            verify(!word("Search"))
            find(page.item, i => i.text === "photos").forceActiveFocus()
            keyClick(Qt.Key_Return)
            compare(root.sent.filter(c => c.cmd === "search")[0].query, "photos")
        }

        // --- who is in a voice channel
        function test_voice_room() {
            core.event({ event: "ready", user: me, conversations: [{ id: "101", kind: "direct", recipients: [ann], last_time: 1 }],
                         servers: [{ id: "500", name: "Friends", icon: null, categories: [{ id: "0", name: "", channels: [{ id: "601", name: "Lounge", kind: 2 }] }] }] })
            store.rooms = { "601": [{ user: "11", person: ann, muted: true, video: true, streaming: true }, { user: "12", person: ben, muted: true }, { user: "1", person: me }] }
            page.setSource("../qml/Sidebar.qml", { store: store })
            page.item.expanded = { "500": true }
            wait(100)
            picture("sidebar-voice")
            const shown = name => all(page.item, i => i.objectName === name).length
            compare([shown("muted"), shown("camera"), shown("sharing")].join(), "2,1,1")
            verify(!find(page.item, i => /LIVE|🔇|📷/.test(i.text ?? "")))
        }

        // --- Skype Home: a mood has a time only when it was seen to change
        function mood(user, status, text) { core.event({ event: "presence", updates: [{ user: user, status: status, mood: text }] }) }
        function test_home() {
            mood("11", "online", "Already so"); mood("12", "online", null)
            compare(store.moodSince["11"], undefined)
            mood("12", "online", "Off to the lake")
            verify(Date.now() - store.moodSince["12"] < 5000)
            page.setSource("../qml/HomeView.qml", { store: store })
            wait(100)
            verify(word("a moment ago via Discord")); verify(word("via Discord"))
            picture("home")
            const then = store.moodSince["12"]
            mood("12", "offline", null); mood("12", "online", "Off to the lake")
            compare(store.moodSince["12"], then, "back again with the same mood: no news")
            mood("12", "offline", null); mood("12", "online", "Something else")
            compare(store.moodSince["12"], undefined, "changed while away: nobody knows when")
            mood("12", "online", "Off to the lake"); verify(store.moodSince["12"] >= then)
            // the next time Dialtone starts
            store.moods = ({}); store.moodSince = ({}); store.presence = ({})
            const kept = JSON.parse(store.prefs.moodTimes)
            kept["12"][1] = Date.now() - 25 * 3600000; store.prefs.moodTimes = JSON.stringify(kept)
            mood("12", "online", "Off to the lake")
            tryVerify(() => !!word("a day ago via Discord"))
            mouseClick(find(page.item, i => i.objectName === "refresh"))
        }

        // --- the profile
        function test_profile() {
            store.moods = { "11": "Makin Minecraft Videos" }; store.presence = { "11": "online" }
            store.profileUser = "11"; store.page = "profile"
            page.setSource("../qml/ProfileView.qml", { store: store })
            wait(100)
            picture("profile")
            const right = text => { const t = word(text); return t.mapToItem(page.item, t.width, 0).x }
            compare(right("Mood"), 377); compare(right("Status"), 377)
            const value = word("Makin Minecraft Videos"); compare(value.mapToItem(page.item, 0, 0).x, 391)
            root.width = 640; wait(50)
            const call = word("Call"); verify(call.mapToItem(page.item, call.width, 0).x <= 640)
            root.width = 850
            store.profileUser = "1"; wait(100)
            picture("profile-mine")
        }

        function test_incoming() {
            const made = Qt.createComponent("../qml/IncomingCallPanel.qml")
            verify(made.status === Component.Ready, made.errorString())
            const panel = made.createObject(root, { store: store, call: { call: "1", channel: "101", name: "Kate Smith", avatar: "", video: false } })
            const name = find(panel.contentItem, i => i.text === "Kate Smith")
            verify(name); compare(name.font.bold, false)
            if (root.pictures !== "") {
                wait(300)
                let done = false
                panel.contentItem.grabToImage(result => { result.saveToFile(root.pictures + "/incoming.png"); done = true })
                tryVerify(() => done)
            }
            panel.destroy()
        }
    }
}
