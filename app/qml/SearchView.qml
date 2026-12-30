// Messages found in a conversation (Return in the search field): Skype's History-like rows,
// the picture, who and when, and what was said with the words found in bold. A row opens
// the conversation.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: view
    required property var store
    readonly property var search: store.search
    color: "white"
    readonly property string uiFont: Theme.ui

    function marked(text) {
        const safe = String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;")
        const words = (search?.query ?? "").split(/\s+/).filter(w => w.length > 1)
            .map(w => w.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"))
        return words.length ? safe.replace(new RegExp("(" + words.join("|") + ")", "gi"), "<b>$1</b>") : safe
    }

    Rectangle {
        id: bar
        width: parent.width; height: 44
        color: "#f4f4f4"
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#d6d6d6" }
        PillButton {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            store: view.store
            label: "Back"
            onClicked: view.store.page = "conversation"
        }
        Text {
            x: 90; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 14; elide: Text.ElideRight
            text: !view.search ? "" : view.search.busy ? "Searching “" + view.search.query + "”…"
                : view.search.total + " messages with “" + view.search.query + "” in " + view.store.title(view.store.conversation(view.search.channel))
            font.family: view.uiFont; font.pixelSize: 12; color: "#555"
        }
    }

    Text {
        anchors.centerIn: parent
        visible: !!view.search && !view.search.busy && view.search.hits.length === 0
        width: parent.width - 60
        horizontalAlignment: Text.AlignHCenter; wrapMode: Text.Wrap
        text: view.search?.error || "Nothing found."
        font.family: view.uiFont; font.pixelSize: 13; color: "#888"
    }

    ListView {
        y: bar.height
        width: parent.width; height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: view.search?.hits ?? []
        delegate: Rectangle {
            required property var modelData
            required property int index
            width: ListView.view.width
            height: Math.max(52, words.implicitHeight + 34)
            color: index % 2 ? "#f6f8fb" : "white"
            Rectangle {
                x: 12; y: 10; width: 32; height: 32; border.color: "#c8c8c8"
                Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop
                        source: modelData.author.avatar || view.store.image("PictureContact46") }
            }
            Text {
                x: 56; y: 8
                text: modelData.author.name
                font.family: view.uiFont; font.pixelSize: 12; font.bold: true; color: "#222"
            }
            Text {
                anchors.right: parent.right; anchors.rightMargin: 14; y: 8
                text: Qt.formatDateTime(new Date(modelData.time), "yyyy/MM/dd HH:mm")
                font.family: view.uiFont; font.pixelSize: 11; color: "#8a8a8a"
            }
            Text {
                id: words
                x: 56; y: 26
                width: parent.width - x - 14
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: view.marked(view.store.wordsOf(modelData.text))
                font.family: view.uiFont; font.pixelSize: 12; color: "#333"
            }
            MouseArea { anchors.fill: parent; onClicked: view.store.open(modelData.channel) }
        }
    }
}
