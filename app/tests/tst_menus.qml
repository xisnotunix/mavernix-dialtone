// The menu bar and the windows it opens (category 3), against a core made of a signal:
//   qmltestrunner -input app/tests/tst_menus.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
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
        function copy(text) { copied = text }
        property var told: []
        property string copied: ""
        function notify(title, body, icon) { told.push(body) }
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
        name: "Menus"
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
            core.event({ event: "ready", user: me, servers: [], features: ["unread", "rename_contact", "rename_group", "block", "remove_friend"], conversations: [
                { id: "101", kind: "direct", recipients: [ann], last_time: 1 },
                { id: "102", kind: "group", name: "Trip", recipients: [ann, ben, cat], last_time: 1 }] })
            core.event({ event: "friends", friends: [ann, ben] })
            const made2 = Qt.createComponent("../qml/AppMenuBar.qml")
            verify(made2.status === Component.Ready, made2.errorString())
            bar = made2.createObject(root, { store: store, host: main, window: null })
        }
        // the main window, as the store makes it
        readonly property var main: root.store.parts.find(p => typeof p.toggleDialPad === "function")
        property var bar: null
        function said(id, author, text, more) {
            return Object.assign({ id: String(id), channel: "101", author: author, text: text, time: new Date(2026, 0, 1, 12, id % 60).getTime(), kind: 0, attachments: [] }, more ?? {})
        }
        // a line of the menu bar by its menus' titles; null when it isn't shown
        function line() {
            let items = bar.menus.find(m => m.title === arguments[0]).items
            for (let i = 1; i < arguments.length; i++) {
                const item = items.find(x => x.visible && !x.separator && (x.subMenu ? x.subMenu.title : x.text) === arguments[i])
                if (!item) return null
                if (i === arguments.length - 1) return item
                items = item.subMenu.items
            }
            return null
        }
        // as the desktop's menu does it: the mark turns, then the item is told
        function choose(item) { verify(item && item.enabled); if (item.checkable) item.toggle(); item.triggered() }
        function shownIn(item, test) {
            if (!item) return null
            if (item.visible !== false && test(item)) return item
            for (const child of item.children ?? []) { const hit = shownIn(child, test); if (hit) return hit }
            return null
        }
        function pressIn(window, text, size) {
            let item = null
            tryVerify(() => !!(item = shownIn(window.contentItem, i => i.text === text && i.width > 0 && (!size || i.font.pixelSize === size))), 1500, "no “" + text + "”")
            wait(300)
            mouseClick(item, 4, item.height / 2)
        }
        function shoot(window, name) {
            if (root.pictures === "") return
            wait(350)
            grabImage(window.contentItem).save(root.pictures + "/" + name + ".png")
        }
        function sent(cmd) { return root.sent.filter(c => c.cmd === cmd) }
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

        function test_menus() {
            // the reference's titles, in its order (reference/vm/ax-menus.json), of the items there are
            const order = {
                File: ["New Conversation…", "Edit Profile…", "Edit Mood Message…", "-", "Close Window", "-", "Change Status", "-", "Sign Out"],
                View: ["as List", "as Pictures", "-", "Make Text Bigger", "Make Text Normal Size", "Make Text Smaller"],
                Contacts: ["Add Contact…", "Show Profile", "Rename…", "-", "Block Contact…", "Manage Blocked Users…", "Delete Contact…"]
            }
            store.page = "contacts"
            for (const title in order) {
                const items = bar.menus.find(m => m.title === title).items.filter(i => i.visible)
                compare(items.slice(0, order[title].length).map(i => i.separator ? "-" : i.subMenu ? i.subMenu.title : i.text).join("|"), order[title].join("|"))
            }
            compare(bar.menus.map(m => m.title).slice(1).join(), "File,Edit,View,Contacts,Conversations,Window,Help")
            // no key twice: Qt would then do nothing
            const keys = []
            const look = items => { for (const i of items) { if (i.subMenu) look(i.subMenu.items); else if (i.shortcut) keys.push(String(i.shortcut)) } }
            for (const m of bar.menus) look(m.items)
            compare(keys.filter((k, i) => keys.indexOf(k) !== i).join(), "")
            verify(!line("Contacts", "Show Profile").enabled)
        }
        function test_oldCore() {
            const had = store.features
            store.features = []
            store.open("101")
            for (const text of ["Rename…", "Block Ann…", "Block Contact…", "Manage Blocked Users…", "Delete Contact…"]) compare(line("Contacts", text), null, text)
            compare(line("Conversations", "Mark Conversation As Unread"), null)
            compare(line("Conversations", "Rename…"), null)
            store.features = had
            verify(line("Contacts", "Block Ann…").enabled)
        }
        function test_status() {
            choose(line("File", "Change Status", "Away"))
            compare(store.myStatus, "idle"); compare(sent("presence")[0].status, "idle")
            verify(line("File", "Change Status", "Away").checked); verify(!line("File", "Change Status", "Online").checked)
            // the chosen one again: its mark stays
            choose(line("File", "Change Status", "Away"))
            verify(line("File", "Change Status", "Away").checked)
            choose(line("File", "Change Status", "Online"))
            verify(!line("File", "Change Status", "Away").checked)
        }
        function test_volume() {
            store.prefs.outputPercent = 100
            choose(line("Conversations", "Increase Volume"))
            compare(sent("audio")[0].output_percent, 110)
            choose(line("Conversations", "Decrease Volume")); choose(line("Conversations", "Decrease Volume"))
            compare(store.prefs.outputPercent, 90)
            store.prefs.outputPercent = 195; choose(line("Conversations", "Increase Volume"))
            compare(store.prefs.outputPercent, 200); verify(!line("Conversations", "Increase Volume").enabled)
            store.prefs.outputPercent = 100
        }
        function test_mood() {
            store.myMood = "Away until Monday"
            choose(line("File", "Edit Mood Message…"))
            const window = store.windows.MoodWindow
            tryVerify(() => window.visible)
            shoot(window, "mood")
            const field = shownIn(window.contentItem, i => typeof i.start === "function")
            compare(field.text, "Away until Monday")
            field.text = "Back\n at last "
            pressIn(window, "Update")
            compare(sent("presence")[0].mood, "Back at last"); verify(!window.visible)
        }
        function test_newConversation() {
            store.open("101")
            choose(line("File", "New Conversation…"))
            wait(300)
            compare(store.title(store.conversation(store.openChannel)), "Untitled")
            verify(shownIn(main.contentItem, i => i.text === "Untitled"))
            shoot(main, "new-conversation")
            pressIn(main, "Ben"); pressIn(main, "Add")
            compare(sent("open_dm")[0].user, "12")
            core.event({ event: "people", requests: [], conversations: store.conversations.concat([{ id: "103", kind: "direct", recipients: [ben], last_time: 1 }]) })
            core.event({ event: "open", channel: "103" })
            compare(store.openChannel, "103"); verify(!store.drafting)
            // with two: a group
            root.sent = []
            store.newConversation(); wait(300)
            pressIn(main, "Ben", 12); pressIn(main, "Ann", 12); pressIn(main, "Add")
            compare(sent("group")[0].users.join(), "12,11"); compare(sent("group")[0].channel, undefined)
            compare(sent("history").length, 0)
            store.open("101"); compare(store.conversation(store.draftId), null)
        }
        function fill() {
            store.messages["101"] = []
            const list = []
            for (let i = 1; i < 60; i++) list.push(said(1000 + i, i % 2 ? ann : me, i === 5 ? "The **lake** photo :) by the lake" : i === 56 ? "Lake again" : i === 20 ? "a ||lake|| secret" : "line " + i))
            store.messages["101"] = list
            store.open("101")
            store.historyLoaded("101", false)
            store.showMain(); wait(300)
            return shownIn(main.contentItem, i => typeof i.selectedText === "function" && typeof i.toEnd === "function")
        }
        function test_find() {
            const chat = fill()
            const inSight = () => { const v = chat.children.find(c => c.positionViewAtEnd !== undefined), r = v.itemAtIndex(chat.chosen.first); return r && r.y + 30 >= v.contentY && r.y < v.contentY + v.height }
            store.findText = ""
            choose(line("Edit", "Find", "Find…"))
            const window = store.windows.FindWindow
            tryVerify(() => window.visible)
            const field = shownIn(window.contentItem, i => typeof i.start === "function")
            field.text = "LAKE"
            shoot(window, "find")
            pressIn(window, "Next")
            compare(chat.selectedText().toLowerCase(), "lake"); compare(chat.byId[chat.selection.from.mid].id, "1056")
            pressIn(window, "Next")
            compare(chat.selection.from.mid, "1005"); compare(chat.selectedText(), "lake"); compare(chat.selection.from.at, 4)
            wait(50); verify(inSight(), "scrolled to it")
            shoot(main, "found")
            choose(line("Edit", "Find", "Find Next")); compare(chat.selection.from.at, 24)
            choose(line("Edit", "Find", "Find Previous")); compare(chat.selection.from.at, 4)
            choose(line("Edit", "Find", "Find Previous")); compare(chat.selection.from.mid, "1056", "round, past the covered spoiler")
            wait(50); verify(inSight())
            field.text = "nowhere"; pressIn(window, "Previous"); compare(store.findSaid, "Not found")
            chat.selection = { from: { mid: "1056", at: 5 }, to: { mid: "1056", at: 10 } }
            choose(line("Edit", "Find", "Use Selection for Find")); compare(store.findText, "again")
            store.page = "contacts"; store.find(1); compare(store.findSaid, "Nowhere to search")
            window.close()
        }
        function test_textSize() {
            const chat = fill()
            const text = chat.children.find(c => c.positionViewAtEnd !== undefined)
            const small = text.itemAtIndex(58).height
            compare(store.prefs.chatTextSize, 13)
            choose(line("View", "Make Text Bigger")); compare(chat.textSize, 15)
            choose(line("View", "Make Text Bigger")); choose(line("View", "Make Text Bigger")); compare(chat.textSize, 22)
            verify(!line("View", "Make Text Bigger").enabled)
            wait(200); verify(text.atYEnd, "stays at its end"); verify(text.itemAtIndex(58).height > small)
            for (let i = 0; i < 9; i++) store.stepTextSize(-1)
            compare(chat.textSize, 9)
            choose(line("View", "Make Text Normal Size")); compare(chat.textSize, 13); wait(100)
            compare(text.itemAtIndex(58).height, small)
            // the message answered, quoted above: its place grows with its words
            store.messages["101"] = [said(1, ann, "A long line :) that is quoted, long enough to need three lines of the large size, and only two of the usual one :D"), said(2, me, "Yes", { reply_to: "1" })]
            store.open("102"); store.open("101"); store.historyLoaded("101", false); wait(200)
            const before = text.itemAtIndex(1).height
            store.prefs.chatTextSize = 22; wait(200)
            verify(text.itemAtIndex(1).height > before + 50, before + " to " + text.itemAtIndex(1).height)
            store.prefs.chatTextSize = 13; wait(200)
            compare(text.itemAtIndex(1).height, before)
        }
        // every size, for the eye: emoticons on their lines, quotes, code, replies, files
        function test_sizes_pictures() {
            store.messages["101"] = [
                said(1, ann, "Did you get the photos? :) They are (coffee) great, and this line is long enough to be set on two lines or even three of them :D"),
                said(2, ann, "> a quote :)\nand **bold**, `code` ||hidden|| https://example.com/a"),
                said(3, me, "Yes!\n```\nlet a = 1\n```", { reply_to: "1" }),
                said(4, ann, "", { attachments: [{ filename: "Plan.pdf", type: "application/pdf", size: 120000, url: "https://example.com/p" }] }),
                said(5, ann, "", { kind: 3 }),
                said(6, me, ":)", { reactions: [{ emoji: "👍", count: 2, me: true }], embeds: [{ title: "A page", provider: "Example", description: "What it is about :)", url: "https://example.com" }] })]
            store.open("101"); store.historyLoaded("101", false); store.showMain()
            for (const size of [9, 13, 18, 22]) { store.prefs.chatTextSize = size; wait(200); shoot(main, "text-" + size)
                const list = shownIn(main.contentItem, i => i.positionViewAtEnd !== undefined && i.following !== undefined)
                list.following = false; list.positionViewAtBeginning(); shoot(main, "text-top-" + size); list.following = true }
            store.prefs.chatTextSize = 13
        }
        // a group without a name keeps none when its made-up title is left as it is: the others would see it
        function test_rename_unchanged() {
            const trip = store.conversations.find(c => c.id === "102")
            let asked = null
            const take = (label, text, ok, done) => { asked = { text: text, done: done } }
            store.textAsked.connect(take)
            root.sent = []
            store.askRenameGroup(trip)
            asked.done(asked.text)
            compare(sent("rename_group").length, 0)
            asked.done("Lake")
            compare(sent("rename_group").length, 1); compare(sent("rename_group")[0].name, "Lake")
            store.textAsked.disconnect(take)
        }
        // "Mark unread messages as read immediately" on a server's channel, not opened yet
        function test_read_at_once_on_server() {
            store.page = "contacts"
            core.event({ event: "servers", servers: [{ id: "500", name: "Lab", categories: [{ id: "", name: "", channels: [{ id: "601", name: "general", kind: 0 }] }] }] })
            store.setNotifyRule("601", { when: "none", words: "", read: true })
            root.sent = []
            core.event({ event: "message", message: said(4100, ann, "a", { channel: "601" }) })
            core.event({ event: "unread", channels: { "601": [true, 0, 0] } })
            compare(sent("read").length, 1); compare(sent("read")[0].channel, "601"); compare(sent("read")[0].message, "4100")
            store.setNotifyRule("601", { when: "mentions", words: "", read: false })
            core.event({ event: "unread", channels: { "601": [true, 0, 0] } })
            compare(sent("read").length, 1)
            core.event({ event: "unread", channels: {} })
        }
        // Discord's client takes one of these at a time: the one put aside says so, and doesn't wait for ever
        function test_pins_and_search() {
            store.open("101")
            store.searchMessages("lake")
            store.loadPins("101")
            verify(!store.search.busy); verify(store.search.error !== "")
            store.searchMessages("lake")
            verify(!store.pins.busy); verify(store.pins.error !== "")
            verify(store.search.busy)
            store.search = null; store.pins = null; store.page = "contacts"
        }
        function test_unread() {
            fill()
            choose(line("Conversations", "Mark Conversation As Unread"))
            compare(sent("unread")[0].message, "1059")
            core.event({ event: "unread", channels: { "101": [true, 1, 0] } })
            compare(store.unread["101"], 1, "counted though it is open")
            choose(line("Conversations", "Mark Conversation As Read"))
            compare(sent("read").pop().message, "1059"); compare(store.unread["101"], undefined)
            core.event({ event: "unread", channels: { "101": [true, 1, 0], "102": [true, 3, 0] } })
            store.conversations.find(c => c.id === "102").last_message = "77"
            root.sent = []
            store.prefs.sendReadReceipts = false
            choose(line("Conversations", "Mark All Conversations As Read"))
            tryVerify(() => sent("read").length === 2)
            store.prefs.sendReadReceipts = true
            compare(sent("read").map(c => c.channel).sort().join(), "101,102")
            core.event({ event: "unread", channels: {} })
            verify(!line("Conversations", "Mark All Conversations As Read").enabled)
        }
        function test_clearRecent() {
            store.open("101")
            choose(line("Conversations", "Clear Recent…"))
            shoot(main, "clear-recent")
            pressIn(main, "Clear Recent")
            verify(store.conversations.every(c => store.isCleared(c))); compare(store.page, "contacts")
            verify(!shownIn(main.contentItem, i => i.text === "RECENT"))
            compare(sent("leave_group").length, 0)
            verify(JSON.parse(store.prefs.clearedRecent)["102"] > 0)
            core.event({ event: "message", message: said(2000, ann, "hi", { time: Date.now() }) })
            verify(!store.isCleared(store.conversation("101")))
            store.open("102"); verify(!store.isCleared(store.conversation("102")))
            store.clearRecent()
            choose(line("Conversations", "Restore Cleared Conversations"))
            compare(line("Conversations", "Restore Cleared Conversations"), null)
            core.event({ event: "unread", channels: {} })
        }
        function rang(message) { const sound = store.parts[0]; sound.stop(); sound.source = ""; core.event({ event: "message", message: message }); return sound.source.toString() !== "" }
        function test_notifications() {
            store.page = "contacts"
            core.event({ event: "servers", servers: [{ id: "500", name: "Lab", categories: [{ id: "", name: "", channels: [{ id: "601", name: "general", kind: 0 }] }] }] })
            let n = 3000
            const from = (channel, text, more) => said(n++, ann, text, Object.assign({ channel: channel }, more ?? {}))
            compare(store.notificationsFor("101"), "all"); compare(store.notificationsFor("601"), "mentions")
            verify(rang(from("101", "a"))); verify(!rang(from("601", "a"))); verify(rang(from("601", "a", { mentions: ["1"] })))
            store.open("102")
            choose(line("Conversations", "Notification Settings…"))
            wait(300)
            pressIn(main, "Notify me only if I or these words are mentioned:")
            const words = shownIn(main.contentItem, i => i.hint !== undefined && typeof i.start === "function")
            words.text = "Lunch  trip"
            shoot(main, "notification-settings")
            pressIn(main, "OK")
            compare(store.notificationsFor("102"), "mentions"); compare(JSON.parse(store.prefs.notifyRules)["102"].words, "Lunch trip")
            store.page = "contacts"
            verify(!rang(from("102", "a triple"))); verify(rang(from("102", "The TRIP!"))); verify(rang(from("102", "a", { mentions: ["1"] })))
            store.setNotifyRule("102", { when: "none", words: "", read: true })
            verify(!rang(from("102", "a", { mentions: ["1"] })))
            root.sent = []
            core.event({ event: "unread", channels: { "102": [true, 4, 0] } })
            compare(sent("read").length, 1); compare(store.unread["102"], undefined)
            store.setNotifyRule("601", { when: "all", words: "" })
            verify(rang(from("601", "a")))
            store.notifyRules = ({}); core.event({ event: "unread", channels: {} }); core.event({ event: "servers", servers: [] })
        }
        function test_contacts() {
            store.open("101")
            choose(line("Contacts", "Rename…"))
            wait(300)
            keyClick(Qt.Key_A, Qt.ControlModifier)
            shoot(main, "rename")
            const field = shownIn(main.contentItem, i => i.maximumLength === 60 && i.text === "Ann")
            field.text = "Annie"
            pressIn(main, "Rename")
            compare(sent("rename_contact")[0].name, "Annie")
            fill()
            core.event({ event: "friends", friends: [Object.assign({ nickname: "Annie" }, ann), ben], blocked: [cat] })
            compare(store.title(store.conversation("101")), "Annie"); compare(store.messages["101"][0].author.name, "Annie"); compare(store.person("11").name, "Annie")
            store.askRename(store.person("11")); wait(300)
            shownIn(main.contentItem, i => i.maximumLength === 60 && i.text === "Annie").text = "Ann"
            pressIn(main, "Rename"); compare(sent("rename_contact").pop().name, "", "their own name again")
            core.event({ event: "friends", friends: [ann, ben], blocked: [cat] })
            compare(store.title(store.conversation("101")), "Ann"); compare(store.messages["101"][0].author.name, "Ann")

            choose(line("Contacts", "Block Ann…"))
            shoot(main, "block")
            compare(sent("block").length, 0, "asks first")
            pressIn(main, "Block"); compare(sent("block")[0].user, "11"); verify(sent("block")[0].blocked)
            choose(line("Contacts", "Delete Contact…"))
            pressIn(main, "Remove"); compare(sent("remove_friend")[0].user, "11")
            core.told = []
            core.event({ event: "action_failed", message: "No." }); compare(core.told.join(), "No.")
        }
        function test_blockedUsers() {
            core.event({ event: "friends", friends: [ann, ben], blocked: [cat, { id: "14", name: "Dan", username: "dan" }] })
            choose(line("Contacts", "Manage Blocked Users…"))
            wait(300)
            pressIn(main, "Cat (cat)")
            shoot(main, "blocked-users")
            const sheet = shownIn(main.contentItem, i => i.text === "Dan (dan)")
            mouseClick(sheet, 4, 4, Qt.LeftButton, Qt.ControlModifier)
            pressIn(main, "Unblock")
            compare(sent("block").length, 1); compare(sent("block")[0].user, "13"); compare(sent("block")[0].blocked, false)
            core.event({ event: "friends", friends: [ann, ben], blocked: [{ id: "14", name: "Dan", username: "dan" }] })
            compare(sent("block").length, 2, "the next when the first is done"); compare(sent("block")[1].user, "14")
            core.event({ event: "friends", friends: [ann, ben], blocked: [] })
            compare(sent("block").length, 2)
            pressIn(main, "Done")
        }
        function test_monitor() {
            core.event({ event: "presence", updates: [{ user: "11", status: "online", mood: "On the train" }, { user: "12", status: "dnd" }] })
            choose(line("Window", "Contacts Monitor"))
            const window = store.windows.ContactsMonitor
            tryVerify(() => window.visible)
            compare(window.people.map(p => p.name).join(), "Ann,Ben")
            shoot(window, "contacts-monitor")
            core.event({ event: "presence", updates: [{ user: "12", status: "offline" }] })
            compare(window.people.map(p => p.name).join(), "Ann")
            wait(100)       // (the list makes its lines anew on the next frame)
            const ann2 = shownIn(window.contentItem, i => i.text === "Ann")
            store.page = "contacts"
            mouseDoubleClickSequence(ann2, 4, 4)
            compare(store.openChannel, "101"); compare(store.page, "conversation")
            window.close(); compare(window.people.length, 0)
        }
    }
}
