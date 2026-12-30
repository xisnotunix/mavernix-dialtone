// A server's forum: its posts as rows (the contacts' list, 58 high), and the sheet for a new
// one. Skype had nothing like it; it is drawn from Skype's own parts.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: page

    property var store: null
    readonly property var forum: store?.forum ?? null
    color: "white"

    function when(time) {
        const then = new Date(time), now = new Date()
        const day = d => new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
        const days = Math.round((day(now) - day(then)) / 86400000)
        return days === 0 ? Qt.formatTime(then, "HH:mm") : days === 1 ? "Yesterday"
            : Qt.formatDate(then, then.getFullYear() === now.getFullYear() ? "d MMM" : "d MMM yyyy")
    }
    function writePost() { sheet.open() }

    // the rows change in place, so an answer coming in doesn't move the list
    ListModel { id: rows }
    property var posts: ({})
    property int revision: 0
    onForumChanged: {
        const list = forum?.posts ?? []
        const map = {}
        for (const post of list) map[post.id] = post
        posts = map
        for (let i = rows.count - 1; i >= 0; i--) if (!(rows.get(i).pid in map)) rows.remove(i)
        for (let i = 0; i < list.length; i++) {
            let at = i
            while (at < rows.count && rows.get(at).pid !== list[i].id) at++
            if (at >= rows.count) rows.insert(i, { pid: list[i].id })
            else if (at !== i) rows.move(at, i, 1)
        }
        revision++
    }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: rows
        delegate: Rectangle {
            id: row
            required property int index
            required property string pid
            readonly property var post: { page.revision; return page.posts[pid] ?? ({ name: "", tags: [] }) }
            readonly property bool fresh: page.store?.discordUnread[pid]?.[0] ?? false
            width: ListView.view.width
            height: 58
            color: index % 2 ? "#f5f7fa" : "white"
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#e4e4e4" }
            Image {
                x: 14; y: 10
                width: 38; height: 38
                sourceSize: Qt.size(76, 76)
                asynchronous: true
                source: row.post.picture || page.store?.image("PictureContact46") || ""
                fillMode: Image.PreserveAspectCrop
            }
            Text {
                id: title
                x: 64; y: 12
                width: Math.min(implicitWidth, when.x - x - 12 - tags.width - 9)
                elide: Text.ElideRight
                text: row.post.name
                textFormat: Text.PlainText
                font.family: Theme.ui; font.pixelSize: 12; font.bold: row.fresh
                color: "#222"
            }
            Row {
                id: tags
                x: title.x + title.width + 9; y: 12
                spacing: 4
                Repeater {
                    model: (row.post.tags ?? []).slice(0, 3)
                    Rectangle {
                        required property string modelData
                        width: tag.implicitWidth + 12; height: 15; radius: 7
                        color: "#dfe7f4"
                        Text { id: tag; anchors.centerIn: parent; text: modelData; textFormat: Text.PlainText; font.family: Theme.ui; font.pixelSize: 10; color: "#42618f" }
                    }
                }
            }
            Text {
                x: 64; y: 32
                width: parent.width - x - 60
                elide: Text.ElideRight
                text: row.post.author ? row.post.author + ": " + (view.store.wordsOf(row.post.text) || "a file") : ""
                textFormat: Text.PlainText
                maximumLineCount: 1
                font.family: Theme.ui; font.pixelSize: 11
                color: "#8a8a8a"
            }
            Text {
                id: when
                anchors.right: parent.right; anchors.rightMargin: 14
                y: 12
                text: row.post.last_time ? page.when(row.post.last_time) : ""
                font.family: Theme.ui; font.pixelSize: 11
                color: "#a9a9a9"
            }
            // its answers
            Rectangle {
                visible: (row.post.count ?? 0) > 0
                anchors.right: parent.right; anchors.rightMargin: 14
                y: 31
                width: Math.max(26, count.implicitWidth + 12); height: 14; radius: 7
                color: "#a8b8d4"
                Text { id: count; anchors.centerIn: parent; text: row.post.count ?? ""; font.family: Theme.ui; font.pixelSize: 10; font.bold: true; color: "white" }
            }
            MouseArea { anchors.fill: parent; onClicked: page.store.open(row.pid) }
        }
        footer: Item {
            width: list.width
            height: 46
            PillButton {
                visible: page.forum?.more === true && !page.forum.loading
                anchors.centerIn: parent
                store: page.store
                label: "Show More"
                onClicked: core.send({ cmd: "forum", channel: page.forum.channel, more: true })
            }
            Text {
                visible: page.forum?.loading === true || !!page.forum?.error || rows.count === 0
                anchors.centerIn: parent
                text: page.forum?.error || (page.forum?.loading ? "Loading…" : "No posts yet.")
                font.family: Theme.ui; font.pixelSize: 11
                color: "#8a8a8a"
            }
        }
    }

    // --- a new post: its title, its first message, its tags
    Popup {
        id: sheet
        popupType: Popup.Item
        modal: true; dim: false
        parent: page
        x: Math.round((page.width - width) / 2); y: 0
        width: 420; height: 262 + (tagList.visible ? tagList.height + 10 : 0)
        padding: 0
        closePolicy: Popup.CloseOnEscape
        property var chosen: []
        property bool sending: false
        readonly property bool ready: title2.text.trim() !== "" && words.text.trim() !== "" && !sending
            && (chosen.length > 0 || page.forum?.needs_tag !== true)
        onOpened: { sending = false; title2.forceActiveFocus() }
        // made: the post opens and what was written goes; refused: it stays, to try again
        Connections {
            target: page.store
            function onMakingChanged() {
                if (!sheet.sending) return
                if (page.store.making === null) { title2.text = ""; words.text = ""; sheet.chosen = []; sheet.sending = false; sheet.close() }
                else if (page.store.making.error) sheet.sending = false
            }
        }
        background: Rectangle { color: "#f0f0f0"; border.color: "#9a9a9a" }
        contentItem: Item {
            component Label: Text { x: 20; font.family: Theme.ui; font.pixelSize: 13; color: "#1e1e1e" }
            component Field: Rectangle { x: 20; width: 380; color: "white"; border.color: "#a9a9a9" }
            Label { y: 13; text: "Title:" }
            Field {
                y: 34; height: 22
                TextInput {
                    id: title2
                    anchors.fill: parent; anchors.margins: 1; anchors.leftMargin: 5; anchors.rightMargin: 5
                    verticalAlignment: TextInput.AlignVCenter
                    font.family: Theme.ui; font.pixelSize: 13
                    maximumLength: 100
                    selectByMouse: true; clip: true
                    KeyNavigation.tab: words
                }
            }
            Label { y: 66; text: "Message:" }
            Field {
                y: 87; height: 110
                ScrollView {
                    anchors.fill: parent; anchors.margins: 1
                    TextArea { id: words; wrapMode: TextArea.Wrap; font.family: Theme.ui; font.pixelSize: 13; selectByMouse: true; KeyNavigation.tab: title2 }
                }
            }
            Flow {
                id: tagList
                visible: (page.forum?.tags ?? []).length > 0
                x: 20; y: 207; width: 380
                spacing: 5
                Repeater {
                    model: page.forum?.tags ?? []
                    Rectangle {
                        required property var modelData
                        readonly property bool on: sheet.chosen.includes(modelData.id)
                        width: name.implicitWidth + 16; height: 18; radius: 9
                        color: on ? "#8b8b8b" : "#dfe7f4"
                        Text { id: name; anchors.centerIn: parent; text: modelData.name; textFormat: Text.PlainText; font.family: Theme.ui; font.pixelSize: 11; color: parent.on ? "white" : "#42618f" }
                        // (Discord takes five at most)
                        MouseArea {
                            anchors.fill: parent
                            onClicked: sheet.chosen = parent.on ? sheet.chosen.filter(t => t !== modelData.id) : sheet.chosen.concat([modelData.id]).slice(0, 5)
                        }
                    }
                }
            }
            Text {
                x: 20; anchors.bottom: parent.bottom; anchors.bottomMargin: 20
                width: 190; elide: Text.ElideRight
                text: page.store?.making?.error || (page.forum?.needs_tag && !sheet.chosen.length ? "Choose a tag." : "")
                font.family: Theme.ui; font.pixelSize: 11; color: "#c0392b"
            }
            Row {
                anchors.right: parent.right; anchors.rightMargin: 20
                anchors.bottom: parent.bottom; anchors.bottomMargin: 17
                spacing: 10
                PillButton { store: page.store; label: "Cancel"; onClicked: sheet.close() }
                PillButton {
                    store: page.store; label: sheet.sending ? "Posting…" : "Post"
                    active: sheet.ready
                    onClicked: if (sheet.ready) { sheet.sending = true; page.store.newPost(page.forum.channel, title2.text.trim(), words.text.trim(), sheet.chosen) }
                }
            }
        }
    }
}
