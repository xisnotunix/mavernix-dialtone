// The conversation under the mouse and the keyboard:
//   qmltestrunner -input app/tests/tst_chat.qml        (QT_QPA_PLATFORM=offscreen)
import QtQuick
import QtTest
import "../qml"
import "../qml/markdown.js" as Markdown

Item {
    id: root
    width: 660; height: 480
    readonly property string projectUrl: Qt.resolvedUrl("../../")
    property var opened: []
    QtObject {
        id: core
        property string copied: ""
        function readText(path) {
            const request = new XMLHttpRequest()
            request.open("GET", root.projectUrl + path, false); request.send()
            return request.responseText
        }
        function copy(text) { copied = text }
    }
    readonly property alias core: core
    QtObject {
        id: store
        property var messages: ({})
        property var uploads: ({})
        property var typing: ({})
        property var serverChannels: ({})
        property var me: ({ id: "1", name: "Alex" })
        property var prefs: ({ showEmoticons: true, animateEmoticons: true, roleColors: true })
        property var emoticonLookup: ({ ":)": "smile" })
        property var emoticonPattern: /:\)/
        property var reacted: null
        property int olderAsked: 0
        property string invited: ""
        function wordsOf(text) { return text }
        signal messageAdded(string channel, var message)
        signal messageChanged(string channel, string id)
        signal historyLoaded(string channel, bool older)
        signal inviteAsked()
        function person(id) { return { id: id, name: id === "2" ? "Jamie" : "Someone" } }
        function image(name) { return "" }
        function react(message, emoji, custom, add) { reacted = [message.id, emoji, custom, add] }
        function loadOlder(channel) { olderAsked++ }
        function lookAtInvite(code) { invited = code }
    }
    NativeChatView { id: chat; anchors.fill: parent; store: store }
    SignalSpy { id: menu; target: chat; signalName: "messageMenu" }

    function said(id, author, text, minute, more) {
        return Object.assign({ id: String(id), channel: "c", author: { id: author, name: author === "1" ? "Alex" : "Jamie" }, text: text,
                               time: new Date(2026, 0, 1, 12, minute).getTime(), kind: 0, attachments: [] }, more ?? {})
    }
    TestCase {
        name: "Chat"; when: windowShown
        function fill(list, channel) {
            chat.channel = ""
            store.messages = { [channel ?? "c"]: list }
            store.reacted = null; core.copied = ""; store.olderAsked = 0; menu.clear()
            chat.channel = channel ?? "c"
            wait(80)
        }
        readonly property var view: chat.children.find(c => c.positionViewAtEnd !== undefined)
        function row(i) { return view.itemAtIndex(i) }
        function at(i, letter) { const w = row(i).words, r = w.positionToRectangle(letter); return w.mapToItem(chat, r.x, r.y + r.height / 2) }

        function test_selectAcross() {
            fill([root.said(1, "2", "Hello there :) friend", 0), root.said(2, "1", "Second one", 10), root.said(3, "2", "Third line", 20)])
            const a = at(0, 6), b = at(2, 5)
            mousePress(chat, a.x, a.y); mouseMove(chat, a.x + 9, a.y + 9, 0, Qt.LeftButton); mouseMove(chat, b.x, b.y, 0, Qt.LeftButton); mouseRelease(chat, b.x, b.y)
            keyClick(Qt.Key_C, Qt.ControlModifier)
            compare(core.copied, "[12:00] Jamie: there :) friend\n[12:10] Alex: Second one\n[12:20] Jamie: Third")
            compare(row(1).words.selectedText, "Second one")
        }
        function test_selectInside() {
            fill([root.said(1, "2", "one  two\nthree :) <@2> four", 0)])
            chat.forceActiveFocus(); keyClick(Qt.Key_A, Qt.ControlModifier); keyClick(Qt.Key_C, Qt.ControlModifier)
            compare(core.copied, "one  two\nthree :) @Jamie four")
            const p = at(0, 6); mouseDoubleClickSequence(chat, p.x, p.y)
            compare(chat.selectedText(), "two")
            mouseClick(chat, p.x, p.y); compare(chat.selectedText(), "")
        }
        function test_linkAndMenu() {
            fill([root.said(1, "2", "see https://discord.gg/abc now", 0)])
            const p = at(0, 10)
            mouseClick(chat, p.x, p.y); compare(store.invited, "abc")
            mouseClick(chat, p.x, p.y, Qt.RightButton)
            compare(menu.count, 1); compare(menu.signalArguments[0][0].id, "1"); compare(menu.signalArguments[0][2], "https://discord.gg/abc")
        }
        function test_react() {
            fill([root.said(1, "2", "hi", 0, { reactions: [{ emoji: "👍", count: 1, me: false }] })])
            mouseClick(chat, 95, 33 + 12 + 13 + 4 + 20 + 4 + 11)      // under the day's name
            compare(store.reacted, ["1", "👍", "", true])
        }
        function test_edit() {
            const m = root.said(1, "2", "before", 0); fill([m, root.said(2, "1", "x", 9)])
            const kept = row(1)
            m.text = "after"; m.edited = true; store.messageChanged("c", "1"); wait(20)
            compare(row(0).words.getText(0, 5), "after"); verify(row(1) === kept, "the other row is left alone")
        }
        function test_deleteAndSend() {
            const list = [root.said(1, "2", "a", 0), root.said(2, "2", "b", 1), root.said("tmp", "1", "c", 9, { pending: true, nonce: "n" })]
            fill(list)
            verify(row(1).followup)
            store.messages.c = [list[1], root.said(3, "1", "c", 9, { nonce: "n" })]; store.messageAdded("c", store.messages.c[1]); wait(20)
            compare(view.count, 2); verify(!row(0).followup); compare(row(1).mid, "3")
        }
        function test_scroll() {
            const list = []; for (let i = 0; i < 80; i++) list.push(root.said(100 + i, i % 2 ? "1" : "2", "line " + i + (i % 7 ? "" : " long".repeat(60)), i))
            fill(list.slice()); wait(100)
            verify(view.atYEnd, "opens at its end")
            list.push(root.said(300, "2", "new", 80)); store.messages.c = list; store.messageAdded("c", list[80]); wait(80)
            verify(view.atYEnd, "stays at its end")
            for (let i = 0; i < 6; i++) mouseWheel(chat, 300, 200, 0, 240)
            wait(400); verify(!view.atYEnd, "the wheel scrolls")
            const y = view.contentY
            list.push(root.said(301, "2", "newer", 81)); store.messageAdded("c", list[81]); wait(80)
            fuzzyCompare(view.contentY, y, 2, "reading above is not disturbed")
            view.contentY = view.originY + 300; wait(50)
            for (let i = 0; i < 30 && !store.olderAsked; i++) { mouseWheel(chat, 300, 200, 0, 480); wait(20) }
            wait(500); verify(store.olderAsked > 0, "the top asks for older")
            const first = view.indexAt(10, view.contentY + 30), mid = row(first).mid, was = row(first).y - view.contentY
            const older = []; for (let i = 0; i < 50; i++) older.push(root.said(10 + i, "2", "old " + i, 0))
            store.messages.c = older.concat(list); store.historyLoaded("c", true); wait(150)
            const now = chat.rowOf(mid); verify(row(now) !== null, "still in sight")
            fuzzyCompare(row(now).y - view.contentY, was, 30, "the place is kept")
        }
        // every place in the shown text has its letter to copy, whatever the formatting
        function test_formatting() {
            const all = ["**bold** *slant* __under__ ~~gone~~ `co*de* :)` :) end", "a\n> q1 **b**\n> q2\nb", "# Big\n## Less\n### Least\n-# small\ntext",
                "- one\n  - two :)\n1. x\nlast", "x\n```js\nlet a = 1\n  b()\n```\ny ||hid :) <@2>||", "```\nonly\n```", "a\n\n> q\n\nb", ">>> all\nof it",
                "[site](https://ex.com/a) and https://a.b/x_y_z_", "||a\nb||\n# ||c||", "\\*no\\* snake_case_name", "2 * 3 * 4"]
            for (const edited of [false, true]) {
                fill(all.map((t, i) => root.said(i + 1, "2", t, i * 10, { edited: edited })))
                for (let i = 0; i < all.length; i++) {
                    view.following = false; view.positionViewAtIndex(i, ListView.Center); view.forceLayout()
                    tryVerify(() => row(i) !== null, 500, all[i])
                    const w = row(i).words, copy = w.said.copy, there = w.getText(0, copy.length)
                    if (!edited) compare(w.length, copy.length, all[i])
                    for (let k = 0; k < copy.length; k++) {
                        const c = there[k]
                        if (c === "\u2028" || c === "\u2029" || c === "\n") compare(copy[k], "\n", all[i] + " @" + k)
                        else if (c === "\ufffc") compare(copy[k], ":)", all[i] + " @" + k)
                        else if (c === "•") compare(copy[k], "-")
                        else compare(c === "\u00a0" ? " " : c, copy[k], all[i] + " @" + k)
                    }
                }
            }
            fill([root.said(1, "2", all[0], 0)])
            chat.selectAll(); compare(chat.selectedText(), "bold slant under gone co*de* :) :) end")
        }
        function test_spoiler() {
            fill([root.said(1, "2", "see ||https://discord.gg/abc|| and ||two||", 0, { embeds: [{ title: "Secret", url: "https://discord.gg/abc" }] }), root.said(2, "1", "answer", 9, { reply_to: "1" })])
            store.invited = ""
            compare(row(0).cards.length, 0)
            const p = at(0, 10)
            verify(row(0).words.coverAt(row(0).words.positionToRectangle(10).x, row(0).words.positionToRectangle(10).y + 8) === 0)
            mouseClick(chat, p.x, p.y); compare(store.invited, "", "the first click only uncovers")
            wait(30)
            compare(row(0).cards.length, 1)
            compare(row(0).words.spoilers.filter(s => s.covered).length, 1, "the other one stays")
            const q = at(0, 10); mouseClick(chat, q.x, q.y); compare(store.invited, "abc")
            compare(Markdown.plain("a ||secret|| **b**"), "a ▇▇▇ b")
            const list = store.messages.c
            chat.channel = ""; chat.channel = "c"; wait(50)
            compare(row(0).words.spoilers.filter(s => s.covered).length, 2, "covered again")
        }
        function test_typing() {
            fill([root.said(1, "2", "a", 0)])
            store.typing = { c: { user: "2", until: Date.now() + 300 } }; compare(chat.typist, "Jamie")
            wait(400); compare(chat.typist, "")
        }
    }
}
