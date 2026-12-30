// "Add people" under the round + (reference/19): "Add people or phone numbers:", a search
// field, your contacts (picture, presence, name) to choose from, Cancel and Add. Adding to a
// direct conversation makes a group of the two and the chosen; to a group, adds them to it.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: popover

    required property var store
    property string channel: ""
    property var chosen: []
    readonly property var conversation: store.conversation(channel)
    readonly property var already: conversation ? (conversation.recipients ?? []).map(r => r.id) : []
    readonly property var people: store.friends
        .filter(f => !already.includes(f.id))
        .filter(f => search.text === "" || f.name.toLowerCase().includes(search.text.toLowerCase())
                     || (f.username ?? "").toLowerCase().includes(search.text.toLowerCase()))
        .slice().sort((a, b) => a.name.localeCompare(b.name))

    width: 258
    height: 284
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: { chosen = []; search.text = ""; search.forceActiveFocus() }

    function toggle(id) {
        chosen = chosen.includes(id) ? chosen.filter(c => c !== id) : chosen.concat([id])
    }
    function add() {
        if (!chosen.length) return
        // a new conversation: with one person it is theirs, with more a group
        if (conversation?.draft && chosen.length === 1) store.messagePerson(chosen[0])
        else if (conversation && conversation.kind === "group" && !conversation.draft) core.send({ cmd: "group", channel: channel, users: chosen })
        else {
            store.awaitingGroup = true
            core.send({ cmd: "group", users: already.concat(chosen) })
        }
        close()
    }

    background: Item {
        // the arrow up to the +
        Canvas {
            x: parent.width - 44; y: -9
            width: 20; height: 10
            onPaint: {
                const g = getContext("2d")
                g.fillStyle = "#f2f2f2"; g.strokeStyle = "#a6a6a6"
                g.beginPath(); g.moveTo(0, 10); g.lineTo(10, 0.5); g.lineTo(20, 10); g.fill(); g.stroke()
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: 4
            color: "#f2f2f2"
            border.color: "#a6a6a6"
        }
    }

    contentItem: Item {
        Text {
            x: 14; y: 14
            text: "Add people or phone numbers:"
            font.family: Theme.ui; font.pixelSize: 12
            color: "#222"
        }
        Rectangle {
            x: 14; y: 36
            width: parent.width - 28; height: 22
            color: "white"
            border.color: search.activeFocus ? "#7aa2d6" : "#a9a9a9"
            TextInput {
                id: search
                anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.ui; font.pixelSize: 12
                clip: true
                Keys.onReturnPressed: {
                    if (popover.chosen.length) popover.add()
                    else if (popover.people.length) popover.toggle(popover.people[0].id)
                }
            }
        }
        Rectangle {
            y: 68
            width: parent.width; height: parent.height - 68 - 46
            color: "white"
            Rectangle { width: parent.width; height: 1; color: "#c9c9c9" }
            Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#c9c9c9" }
            ListView {
                anchors.fill: parent; anchors.topMargin: 1; anchors.bottomMargin: 1
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: popover.people
                delegate: Rectangle {
                    required property var modelData
                    readonly property bool picked: popover.chosen.includes(modelData.id)
                    width: ListView.view.width
                    height: 34
                    color: picked ? "#3d80df" : "white"
                    Rectangle {
                        x: 8; anchors.verticalCenter: parent.verticalCenter
                        width: 26; height: 26
                        border.color: "#c8c8c8"
                        Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop
                                source: modelData.avatar || popover.store.image("PictureContact46") }
                    }
                    Image { x: 42; anchors.verticalCenter: parent.verticalCenter; source: popover.store.presenceImage(popover.store.presenceOf(modelData.id)) }
                    Text {
                        x: 64; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - 10
                        elide: Text.ElideRight
                        text: modelData.name
                        font.family: Theme.ui; font.pixelSize: 12
                        color: parent.picked ? "white" : "#222"
                    }
                    MouseArea { anchors.fill: parent; onClicked: popover.toggle(modelData.id) }
                }
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 12
            anchors.bottom: parent.bottom; anchors.bottomMargin: 11
            spacing: 6
            PillButton { label: "Cancel"; store: popover.store; onClicked: popover.close() }
            PillButton { label: "Add"; store: popover.store; active: popover.chosen.length > 0; onClicked: popover.add() }
        }
    }
}
