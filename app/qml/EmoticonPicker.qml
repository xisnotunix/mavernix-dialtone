// Skype 6's emoticon menu: its emoticons in a grid on a white popover, each one's name and
// shortcut along the bottom under the mouse; a click writes the shortcut into the message.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: picker

    required property var store
    signal picked(string shortcut, string id)
    // only these emoticons (by id), when given
    property var only: null

    readonly property var shown: store.emoticons.set.filter(e => e.visible && e.shortcuts.length && (!only || only.includes(e.id)))
    property var hovered: null
    readonly property int columns: 12
    readonly property int cell: 26

    width: columns * cell + 16
    height: Math.ceil(shown.length / columns) * cell + 44
    padding: 8
    modal: false
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside

    background: Rectangle {
        color: "white"
        radius: 6
        border.color: "#a9a9a9"
        // a soft shadow under the popover
        Rectangle { z: -1; anchors.fill: parent; anchors.margins: -1; anchors.topMargin: 1; radius: 7; color: "#30000000" }
    }

    contentItem: Item {
        Grid {
            id: grid
            columns: picker.columns
            Repeater {
                model: picker.shown
                Rectangle {
                    required property var modelData
                    width: picker.cell; height: picker.cell
                    radius: 4
                    color: hover.hovered ? "#d9e7f8" : "transparent"
                    Image {
                        anchors.centerIn: parent
                        width: 20; height: 20
                        source: projectUrl + "chat-style/emoticons/" + modelData.id + ".png"
                        sourceClipRect: Qt.rect(0, modelData.frame * 20, 20, 20)
                    }
                    HoverHandler { id: hover; onHoveredChanged: if (hovered) picker.hovered = modelData }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: { picker.picked(modelData.shortcuts[0], modelData.id); picker.close() }
                    }
                }
            }
        }
        Rectangle { y: grid.height + 6; width: parent.width; height: 1; color: "#e2e2e2" }
        Text {
            y: grid.height + 12
            x: 4
            text: picker.hovered ? picker.hovered.name : "Emoticons"
            font.family: Theme.ui; font.pixelSize: 11; font.bold: true
            color: "#444"
        }
        Text {
            y: grid.height + 12
            anchors.right: parent.right; anchors.rightMargin: 4
            text: picker.hovered ? picker.hovered.shortcuts.slice(0, 3).join("   ") : ""
            font.family: Theme.ui; font.pixelSize: 11
            color: "#888"
        }
    }
}
