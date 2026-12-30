// A conversation's pinned messages, in a popover under its header like Add People's: who, when
// and what was said, latest pin first. A row goes to its message when the chat has it; where
// you may pin, "Unpin" shows under the mouse.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: popover

    required property var store
    property string channel: ""
    readonly property var pins: store.pins?.channel === channel ? store.pins : null
    readonly property var hits: pins?.hits ?? []
    signal chosen(string id)

    width: 340
    height: Math.min(360, Math.max(120, 38 + rows.contentHeight), parent ? parent.Window.height - 130 : 360)
    padding: 0
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onAboutToShow: store.loadPins(channel)
    onChannelChanged: close()

    background: Item {
        // the arrow up to the words that opened it
        Canvas {
            x: 24; y: -9
            width: 20; height: 10
            onPaint: {
                const g = getContext("2d")
                g.fillStyle = "#f2f2f2"; g.strokeStyle = "#a6a6a6"
                g.beginPath(); g.moveTo(0, 10); g.lineTo(10, 0.5); g.lineTo(20, 10); g.fill(); g.stroke()
            }
        }
        Rectangle { anchors.fill: parent; radius: 4; color: "#f2f2f2"; border.color: "#a6a6a6" }
    }
    contentItem: Item {
        Text {
            x: 14; y: 11
            text: "Pinned messages"
            font.family: Theme.ui; font.pixelSize: 12
            color: "#222"
        }
        Rectangle {
            x: 1; y: 34
            width: parent.width - 2; height: parent.height - y - 4
            color: "white"
            Rectangle { width: parent.width; height: 1; color: "#c9c9c9" }
            Text {
                anchors.centerIn: parent
                visible: popover.hits.length === 0
                width: parent.width - 40
                horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
                text: popover.pins?.error || (popover.pins?.busy ? "Loading…" : "No pinned messages.")
                font.family: Theme.ui; font.pixelSize: 12; color: "#888"
            }
            ListView {
                id: rows
                anchors.fill: parent; anchors.topMargin: 1
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: popover.hits
                // the next page, when its end comes in sight
                onAtYEndChanged: if (atYEnd && contentHeight > height && popover.pins?.more && !popover.pins.busy) popover.store.loadPins(popover.channel, popover.pins.more)
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool here: { void popover.store.messagesRevision; return (popover.store.messages[popover.channel] ?? []).some(m => m.id === modelData.id) }
                    width: ListView.view.width
                    height: Math.max(52, words.height + 34)
                    color: index % 2 ? "#f6f8fb" : "white"
                    HoverHandler { id: over }
                    MouseArea {
                        anchors.fill: parent
                        enabled: row.here
                        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                        onClicked: { popover.close(); popover.chosen(row.modelData.id) }
                    }
                    Rectangle {
                        x: 12; y: 10; width: 32; height: 32; border.color: "#c8c8c8"
                        Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop
                                source: row.modelData.author.avatar || popover.store.image("PictureContact46") }
                    }
                    Text {
                        x: 56; y: 8
                        width: when.x - x - 8; elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: row.modelData.author.name
                        font.family: Theme.ui; font.pixelSize: 12; font.bold: true; color: "#222"
                    }
                    Text {
                        id: when
                        anchors.right: parent.right; anchors.rightMargin: 14; y: 8
                        visible: !unpin.visible
                        text: Qt.formatDateTime(new Date(row.modelData.time), "yyyy/MM/dd HH:mm")
                        font.family: Theme.ui; font.pixelSize: 11; color: "#8a8a8a"
                    }
                    Text {
                        id: unpin
                        anchors.right: parent.right; anchors.rightMargin: 14; y: 8
                        visible: over.hovered && popover.store.canPin(popover.channel)
                        text: "Unpin"
                        font.family: Theme.ui; font.pixelSize: 11; color: "#007ec4"
                        MouseArea {
                            anchors.fill: parent; anchors.margins: -5
                            cursorShape: Qt.PointingHandCursor
                            onClicked: popover.store.pin(row.modelData, false)
                        }
                    }
                    Text {
                        id: words
                        x: 56; y: 26
                        width: parent.width - x - 14
                        wrapMode: Text.Wrap; maximumLineCount: 5; elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: popover.store.wordsOf(row.modelData.text) || (row.modelData.files ?? []).join(", ")
                        font.family: Theme.ui; font.pixelSize: 12; color: "#333"
                    }
                }
            }
        }
    }
}
