// Mentions, pasted pictures, pinned messages, leaving a server and stickers, against a core made of a signal:
//   qmltestrunner -input app/tests/tst_discord.qml        (QT_QPA_PLATFORM=offscreen QML_XHR_ALLOW_FILE_READ=1)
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
        // the clipboard: a picture's path, "" for none
        property string held: ""
        property var dropped: []
        function clipboardPicture() { return held }
        function dropPicture(path) { dropped = dropped.concat([path]) }
        property var told: []
        function notify(title, body, icon) { told = told.concat([title]) }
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
        name: "Discord"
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
            ready(["pins", "leave_server"])
        }
        readonly property var jamie: ({ id: "21", name: "Jamie Lee", username: "jamie", avatar: null })
        readonly property var jamie2: ({ id: "22", name: "Jamie Lee", username: "leejamie", avatar: null })
        readonly property var servers: [
            { id: "500", name: "Garden", icon: null, can_leave: true, roles: [["900", "#ff0000", "Keepers"]], categories: [{ id: "", name: "", channels: [
                { id: "601", name: "general", kind: 0, can_pin: true, other_stickers: true }, { id: "602", name: "plants", kind: 0, can_pin: false, other_stickers: false }] }] },
            { id: "501", name: "Mine", icon: null, can_leave: false, categories: [{ id: "", name: "", channels: [{ id: "611", name: "attic", kind: 0 }] }] }]
        function ready(features) {
            core.event({ event: "ready", user: me, features: features, servers: servers, conversations: [
                { id: "101", kind: "direct", recipients: [ann], last_time: 1 },
                { id: "102", kind: "group", name: "Trip", recipients: [ann, ben, cat, jamie, jamie2], last_time: 1 }] })
        }
        // a conversation on the screen, its field empty and with the keyboard
        property var field: null
        property var names: null
        function show(channel) {
            page.source = ""
            if (!(channel in store.messages)) store.messages[channel] = []
            store.open(channel)
            page.setSource("../qml/ConversationView.qml", { store: store })
            field = find(page.item, i => i.pastePicture !== undefined && i.cursorPosition !== undefined)
            names = find2(page.item, i => i.tints !== undefined)
            field.forceActiveFocus()
            wait(60)
            root.sent = []
        }
        // the main window's own conversation view, brought here for the keyboard: drafts are its
        // business, and a second view beside it would take them
        property var own: null
        function showOwn(channel) {
            page.source = ""; wait(0)
            const main = store.parts.find(p => typeof p.toggleDialPad === "function")
            own = { item: find2(main.contentItem, i => typeof i.startEditing === "function") }
            own.home = own.item.parent
            own.item.parent = root; own.item.anchors.fill = root
            store.open(channel)
            field = find(own.item, i => i.pastePicture !== undefined && i.cursorPosition !== undefined)
            names = find2(own.item, i => i.tints !== undefined)
            field.forceActiveFocus(); wait(60)
            root.sent = []
        }
        function cleanup() { if (own) { own.item.parent = own.home; own.item.anchors.fill = own.home; own = null } }
        function find2(item, test) {
            if (test(item)) return item
            for (const child of item.children ?? []) { const hit = find2(child, test); if (hit) return hit }
            return null
        }
        function type(text) { for (const c of text) { if (c === "@") field.insert(field.cursorPosition, c); else keyClick(c); } wait(20) }
        function last(cmd) { return root.sent.filter(c => c.cmd === cmd).pop() }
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


        function test_mention() {
            show("102")
            type("hi @")
            verify(names.visible); compare(names.found.length, 5)
            picture("mention-all")
            type("ja")
            compare(names.found.map(p => p.id).join(), "21,22")
            picture("mention")
            keyClick(Qt.Key_Down); keyClick(Qt.Key_Return)
            compare(field.text, "hi @Jamie Lee "); verify(!names.visible)
            compare(root.sent.filter(c => c.cmd === "send").length, 0)
            type("and @an"); keyClick(Qt.Key_Tab)
            compare(field.text, "hi @Jamie Lee and @Ann ")
            compare(names.marks.length, 2); verify(names.tints.length >= 2)
            picture("mention-chosen")
            // words put before them move them along
            field.cursorPosition = 0; type("oh ")
            keyClick(Qt.Key_Return)
            compare(last("send").text, "oh hi <@22> and <@11>")
            compare(field.text, ""); compare(names.marks.length, 0)
        }
        // what is typed stays with its conversation, mentions and all
        function test_drafts() {
            showOwn("101")
            field.text = "for Ann only"
            store.open("102"); compare(field.text, "")
            type("hi @ben"); keyClick(Qt.Key_Return)
            store.open("101"); compare(field.text, "for Ann only")
            keyClick(Qt.Key_Return); compare(last("send").channel, "101"); compare(field.text, "")
            store.open("102"); compare(field.text, "hi @Ben "); compare(names.marks.length, 1)
            keyClick(Qt.Key_Return); compare(last("send").text, "hi <@12>"); compare(last("send").channel, "102")
            store.open("101"); compare(field.text, "")
            // the page changed and back
            field.text = "later"; store.page = "contacts"; store.open("101"); compare(field.text, "later")
            field.text = ""
        }
        // an edit left behind is given up: never sent as a new message; the draft under it comes back
        function test_draft_and_edit() {
            showOwn("101")
            const m = { id: "7301", channel: "101", author: me, kind: 0, time: Date.now(), attachments: [], text: "old words" }
            store.messages["101"] = [m]; store.messageAdded("101", m)
            field.text = "a draft"
            own.item.startEditing(m); compare(field.text, "old words")
            store.open("102"); compare(store.editing, null); compare(field.text, "")
            store.open("101"); compare(field.text, "a draft")
            own.item.startEditing(m); store.open("101"); compare(store.editing, null); compare(field.text, "a draft")
            own.item.startEditing(m); type("!"); keyClick(Qt.Key_Return)
            compare(last("edit").text, "old words!"); compare(field.text, "a draft")
            own.item.startEditing(m); keyClick(Qt.Key_Escape); compare(field.text, "a draft")
            compare(root.sent.filter(c => c.cmd === "send").length, 0)
            field.text = ""
        }
        // Discord didn't take a message: its words come back
        function test_not_sent() {
            showOwn("101")
            const fail = c => core.event({ event: "send_result", nonce: c.nonce, ok: false, error: "no" })
            field.text = "one"; keyClick(Qt.Key_Return); const first = last("send")
            compare(field.text, "")
            fail(first); compare(field.text, "one")
            keyClick(Qt.Key_Return); const again = last("send"); field.text = "two"
            fail(again); compare(field.text, "one\ntwo")
            // while another conversation is open
            keyClick(Qt.Key_Return); const third = last("send"); store.open("102")
            fail(third); compare(field.text, ""); store.open("101"); compare(field.text, "one\ntwo")
            // taken: nothing comes back
            keyClick(Qt.Key_Return); const sent = last("send")
            core.event({ event: "send_result", nonce: sent.nonce, ok: true, message: { id: "7401", channel: "101", author: me, kind: 0, time: Date.now(), attachments: [], text: sent.text } })
            fail(sent); compare(field.text, "")
        }
        // the words of a message outside the chat: names, no codes
        function test_words_of() {
            show("101")
            compare(store.wordsOf("<@11> see <#601> <#99999> <:pog:123> <a:hop:45> **now**"), "@Ann see #general #channel :pog: :hop: now")
        }
        function test_mention_words() {
            show("102")
            type("mail ann@"); verify(!names.visible)
            type("ex.com @everyone"); verify(!names.visible)
            keyClick(Qt.Key_Return)
            compare(last("send").text, "mail ann@ex.com @everyone")
            type("@ann"); verify(names.visible)
            keyClick(Qt.Key_Escape); wait(20); verify(!names.visible)
            type("a"); verify(!names.visible)
            keyClick(Qt.Key_Return)
            compare(last("send").text, "@anna")          // words, nobody named
            type("@Jamie Lee is"); verify(!names.visible)
            keyClick(Qt.Key_Return)
            compare(last("send").text, "@Jamie Lee is")
            // a letter taken from a name: words again, and the list is back
            type("@ben"); keyClick(Qt.Key_Return); compare(names.marks.length, 1)
            keyClick(Qt.Key_Backspace); compare(names.marks.length, 1)
            keyClick(Qt.Key_Backspace); wait(20); compare(names.marks.length, 0); verify(names.visible)
            keyClick(Qt.Key_Escape); wait(20); field.text = ""
            // the sign twice, then a chosen name between others
            type("@@"); wait(20); field.text = ""
            type("@cat"); keyClick(Qt.Key_Return); field.cursorPosition = 0; type("@"); keyClick(Qt.Key_Escape)
            compare(names.written(), "@<@13> ")
            field.text = ""
        }
        function test_mention_mouse() {
            show("102")
            type("@be"); verify(names.visible)
            mouseClick(names, 60, 14); compare(field.text, "@Ben "); verify(field.activeFocus)
            field.text = ""
        }
        function test_mention_edit() {
            show("102")
            const m = { id: "7001", channel: "102", author: me, kind: 0, time: Date.now(), attachments: [], text: "ask <@22> or <@!11>, <@&900> in <#601> <@999>" }
            store.messages["102"] = [m]; store.messageAdded("102", m)
            page.item.startEditing(m)
            compare(field.text, "ask @Jamie Lee or @Ann, @Keepers in #general @Someone")
            field.cursorPosition = field.text.length
            keyClick(Qt.Key_Return); compare(last("edit"), undefined)      // nothing changed
            page.item.startEditing(m); type("!"); keyClick(Qt.Key_Return)
            compare(last("edit").text, m.text + "!")
        }
        function test_mention_server() {
            show("601")
            const m = { id: "7101", channel: "601", author: ben, author_nick: "Benny", kind: 0, time: Date.now(), attachments: [], text: "x" }
            store.messages["601"] = [m]; store.messageAdded("601", m)
            type("@"); compare(names.found.map(p => p.name).join(), "Benny")
            compare(root.sent.filter(c => c.cmd === "members").length, 1)
            core.event({ event: "members", channel: "601", total: 2, rows: [{ group: "Online", count: 2 }, { user: jamie, roles: [] }, { user: ben, roles: [] }, { user: me, roles: [] }] })
            compare(names.found.map(p => p.name).join(), "Benny,Jamie Lee")
            keyClick(Qt.Key_Return)
            type("see #pl"); verify(names.visible); keyClick(Qt.Key_Return); keyClick(Qt.Key_Return)
            compare(last("send").text, "<@12> see <#602>")
        }
        function test_no_mentions() {
            for (const place of [store.echoId, "smsto:5550100"]) {
                show(place)
                type("@"); verify(!names.visible, place)
                core.held = "/nowhere.png"; verify(!field.pastePicture()); core.held = ""
                field.text = ""
            }
        }
        function test_paste() {
            store.moods = { "11": "a long mood ".repeat(20) }
            show("101")
            core.dropped = []; core.held = ""
            verify(!field.pastePicture())
            core.held = decodeURIComponent(Qt.resolvedUrl("../../assets/icons/SkypeBlue_512x512.png").toString().replace("file://", ""))
            keyClick(Qt.Key_V, Qt.ControlModifier)
            tryVerify(() => word("Send picture to Ann")); wait(400)
            picture("paste")
            keyClick("h"); keyClick("i"); keyClick(Qt.Key_Escape); wait(300)
            compare(core.dropped.length, 1); compare(last("send_file"), undefined)
            keyClick(Qt.Key_V, Qt.ControlModifier); wait(300)
            keyClick("h"); keyClick("i"); keyClick(Qt.Key_Return); wait(300)
            const sent = last("send_file")
            compare(sent.path, core.held); compare(sent.text, "hi"); compare(core.dropped.length, 1)
            core.event({ event: "send_result", channel: "101", nonce: sent.nonce, ok: true, message: { id: "7201", channel: "101", nonce: sent.nonce, author: me, text: "hi", time: Date.now(), kind: 0, attachments: [] } })
            compare(core.dropped.length, 2)
            core.held = ""
        }
        function hit(id, who, text, files) { return { id: id, channel: "601", author: who, text: text, time: new Date(2026, 5, 1, 12, 0).getTime(), files: files ?? [] } }
        function test_pins() {
            show("601")
            const m = { id: "7301", channel: "601", author: ben, kind: 0, time: Date.now(), attachments: [], text: "x" }
            store.messages["601"] = [m]; store.messageAdded("601", m)
            press("Pinned messages")
            compare(last("pins").channel, "601")
            core.event({ event: "pins", channel: "601", more: null, hits: [hit("7301", ben, "Meet at **six** by the gate, <@21>"), hit("7302", cat, "", ["map.png"])] })
            wait(100); picture("pins")
            verify(word("map.png")); verify(store.isPinned(m))
            mouseMove(word("map.png"), 5, 5); wait(50); press("Unpin")
            compare(last("pin").message, "7302"); compare(last("pin").pinned, false)
            core.event({ event: "pinned", channel: "601", message: "7302", pinned: false, ok: true }); compare(store.pins.hits.length, 1)
            keyClick(Qt.Key_Escape); wait(50)
            core.told = []; core.event({ event: "pinned", channel: "601", message: "7301", pinned: true, ok: false, error: "no" }); compare(core.told.length, 1)
            verify(store.canPin("601")); verify(!store.canPin("602")); verify(store.canPin("101")); verify(!store.canPin(store.echoId))
        }
        function test_leave() {
            store.open("601")
            page.setSource("../qml/Sidebar.qml", { store: store }); wait(100)
            press("Mine", Qt.RightButton); wait(100); verify(!word("Leave Server…"))
            press("Garden", Qt.RightButton); wait(100); picture("leave-menu"); press("Leave Server…")
            wait(400); picture("leave"); verify(word("Are you sure you want to leave “Garden”?"))
            press("Cancel"); wait(300); compare(last("leave_server"), undefined)
            press("Garden", Qt.RightButton); press("Leave Server…"); wait(300); press("Leave")
            compare(last("leave_server").server, "500")
            core.event({ event: "servers", servers: [servers[1]] })
            compare(store.openChannel, ""); compare(store.page, "contacts")
            core.event({ event: "servers", servers: servers })
        }
        function test_stickers() {
            show("602")
            const picker = find2(page.item, i => i.source !== undefined && String(i.source).endsWith("EmoticonMenu.png"))
            mouseClick(picker); wait(100)
            compare(root.sent.filter(c => c.cmd === "stickers").length, 1); verify(!word("Stickers"))
            const face = Qt.resolvedUrl("../../assets/icons/SkypeBlue_512x512.png").toString()
            const set = (name, guild, n) => ({ name: name, guild: guild, stickers: Array.from({ length: n }, (v, i) => ({ id: guild + "0" + i, name: name + " " + i, format: 1, url: face })) })
            core.event({ event: "stickers", anywhere: true, sets: [set("Mine", "501", 2), set("Garden", "500", 6), { name: "Pack", guild: null, stickers: [{ id: "1", name: "w", format: 3, url: null }] }] })
            compare(store.stickersFor("602").map(s => s.name).join(), "Garden")       // no other servers' here
            compare(store.stickersFor("601").map(s => s.name).join(), "Garden,Mine")
            compare(store.stickersFor("101").length, 2); compare(store.stickersFor(store.echoId).length, 0)
            wait(50); picture("emoticons"); press("Stickers"); wait(200); picture("stickers")
            const one = find2(root.Window.window.contentItem, i => i.modelData && i.modelData.id === "50003" && i.width > 0)
            mouseClick(one)
            compare(last("send").sticker, "50003"); compare(last("send").text, "")
            core.event({ event: "stickers", anywhere: false, sets: [set("Mine", "501", 2)] }); compare(store.stickersFor("101").length, 0)
        }
        // a core that can do none of it, as those before
        function test_older_core() {
            ready(undefined)
            show("601")
            verify(!word("Pinned messages")); verify(!store.canPin("601"))
            page.setSource("../qml/Sidebar.qml", { store: store }); wait(100)
            press("Garden", Qt.RightButton); wait(100); verify(!word("Leave Server…"))
            ready(["pins", "leave_server"])
        }
    }
}
