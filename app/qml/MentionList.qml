// Naming someone in the message field: "@" opens this list of the people here (on a server "#"
// its channels) over the field, drawn as Skype's menus; the arrows and Return or Tab, or the
// mouse, choose; Esc closes it. It also keeps which words of the field are mentions (mentions.js).

import QtQuick
import "mentions.js" as Mentions

Rectangle {
    id: list

    required property var store
    required property TextEdit field
    property string channel: ""
    // where people can be named: Discord's conversations
    readonly property bool able: store.onDiscord(channel)

    property var marks: []
    property var asked: null         // {at, sign, words}
    property int closedAt: -1        // the sign the list was closed at with Esc
    property int chosen: 0
    readonly property var place: store.serverChannels[channel] ?? null
    readonly property var found: !asked ? [] : Mentions.matching(asked.sign === "#" ? channels() : people(), asked.words)
    readonly property int rows: Math.min(8, found.length)
    onFoundChanged: { chosen = 0; view.positionViewAtBeginning() }

    // on a server those who wrote here, latest first, then its members as far as they are known
    function people() {
        const here = store.conversation(channel), known = new Map()
        const add = (user, name) => {
            if (!user || !/^[0-9]+$/.test(user.id) || user.id === store.me?.id || known.has(user.id)) return
            known.set(user.id, { id: user.id, name: name || user.name, username: user.username ?? "", avatar: user.avatar ?? "" })
        }
        if (!place) for (const user of here?.recipients ?? []) add(user)
        else {
            void store.messagesRevision
            for (const m of (store.messages[channel] ?? []).slice().reverse()) if (!m.localKind) add(m.author, m.author_nick)
            if (store.members?.channel === channel) for (const row of store.members.rows) add(row.user)
        }
        return Array.from(known.values())
    }
    function channels() {
        const all = []
        for (const category of place?.server.categories ?? []) for (const c of category.channels) all.push({ id: c.id, name: c.name, channel: true })
        return all
    }

    // the field's text as it is sent, and a message's text put into the field
    function written() { return Mentions.written(field.text, marks) }
    function write(raw) {
        // (asked anew: "able" may not have followed the channel yet)
        const read = store.onDiscord(channel) ? Mentions.read(raw, (sign, id) => {
            const one = sign === "#" ? null : people().find(p => p.id === id)
            return one ? "@" + one.name : store.mentionName(sign, id)
        }) : { text: raw, marks: [] }
        field.text = read.text
        marks = read.marks
        field.cursorPosition = field.text.length
    }

    property string was: ""
    function look() {
        const now = able && field.activeFocus && field.selectionStart === field.selectionEnd
            ? Mentions.asked(field.text, field.cursorPosition, marks, place ? "@#" : "@") : null
        if (!now || now.at !== closedAt) closedAt = -1
        const next = now && closedAt < 0 ? now : null
        if (JSON.stringify(next) === JSON.stringify(asked)) return
        // who else is on the server: asked of Discord once a name is wanted
        if (next && next.sign === "@" && place) store.loadMembers(channel)
        if (next) {
            const at = field.mapToItem(parent, field.positionToRectangle(next.at).x, 0)
            x = Math.max(4, Math.min(at.x - 10, parent.width - width - 4))
        }
        asked = next
    }
    Connections {
        target: list.field
        function onTextChanged() {
            list.marks = Mentions.follow(list.marks, list.was, list.field.text, list.field.cursorPosition)
            list.was = list.field.text
            if (!"@#".includes(list.was[list.closedAt] ?? " ")) list.closedAt = -1
            // (the cursor takes its place a moment after the text)
            Qt.callLater(list.look)
        }
        function onCursorPositionChanged() { Qt.callLater(list.look) }
        function onActiveFocusChanged() { Qt.callLater(list.look) }
    }
    onChannelChanged: { asked = null; closedAt = -1; Qt.callLater(look) }

    function choose(one) {
        const at = asked.at, label = asked.sign + one.name
        const next = field.text[field.cursorPosition] ?? ""
        field.remove(at, field.cursorPosition)
        field.insert(at, label + (/\s/.test(next) ? "" : " "))
        marks = marks.concat([{ from: at, to: at + label.length, label: label, raw: "<" + (one.channel ? "#" : "@") + one.id + ">" }])
        field.cursorPosition = at + label.length + 1
        asked = null
    }
    // a key pressed in the field: true when it was for the list
    function key(key) {
        look()
        if (!visible) return false
        if (key === Qt.Key_Escape) { closedAt = asked.at; asked = null }
        else if (key === Qt.Key_Up) chosen = (chosen + found.length - 1) % found.length
        else if (key === Qt.Key_Down) chosen = (chosen + 1) % found.length
        else choose(found[chosen])
        return true
    }

    // where the mentions stand in the field, a piece a line, to tint them as the chat does
    readonly property var tints: {
        const pieces = [], text = field.text
        void field.width
        for (const m of marks) {
            if (text.slice(m.from, m.to) !== m.label) continue
            let from = field.positionToRectangle(m.from), right = from.x
            for (let i = m.from + 1; i <= m.to; i++) {
                const r = field.positionToRectangle(i)
                if (r.y !== from.y) { pieces.push(Qt.rect(from.x, from.y, field.width - from.x, from.height)); from = r }
                right = r.x
            }
            if (right > from.x) pieces.push(Qt.rect(from.x, from.y, right - from.x, from.height))
        }
        return pieces
    }

    visible: rows > 0
    z: 3
    width: 250
    height: rows * 20 + 8
    color: "#f5f5f5"
    radius: 5
    border.color: "#b8b8b8"
    ListView {
        id: view
        anchors.fill: parent; anchors.margins: 4
        clip: true
        interactive: list.found.length > list.rows
        boundsBehavior: Flickable.StopAtBounds
        model: list.found
        currentIndex: list.chosen
        highlightFollowsCurrentItem: false
        onCurrentIndexChanged: positionViewAtIndex(currentIndex, ListView.Contain)
        delegate: Rectangle {
            id: line
            required property var modelData
            required property int index
            readonly property bool chosen: index === list.chosen
            width: ListView.view.width; height: 20
            color: chosen ? "#3d80df" : "#f5f5f5"
            Image {
                x: 6; anchors.verticalCenter: parent.verticalCenter
                width: line.modelData.channel ? 14 : 16; height: width
                sourceSize: Qt.size(32, 32)
                fillMode: Image.PreserveAspectCrop
                source: line.modelData.channel ? list.store.image("ContactsChat") : line.modelData.avatar || list.store.image("PictureContact46")
            }
            Text {
                id: name
                x: 28; anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - x - 8 - (user.text === "" ? 0 : Math.min(user.implicitWidth, 80) + 8))
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: line.modelData.name
                font.family: Theme.ui; font.pixelSize: 13
                color: line.chosen ? "white" : "#1e1e1e"
            }
            // two people can share a name, never a username
            Text {
                id: user
                anchors.right: parent.right; anchors.rightMargin: 8
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - name.x - name.width - 16)
                elide: Text.ElideRight
                textFormat: Text.PlainText
                text: line.modelData.username ?? ""
                font.family: Theme.ui; font.pixelSize: 11
                color: line.chosen ? "white" : "#8a8a8a"
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                onPositionChanged: list.chosen = line.index
                onClicked: list.choose(line.modelData)
            }
        }
    }
}
