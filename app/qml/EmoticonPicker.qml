// Skype 6's emoticon menu: its emoticons in a grid on a white popover, each one's name and
// shortcut along the bottom under the mouse; a click writes the shortcut into the message.
// With stickers to send (Discord's, which Skype had not) a second tab shows them, server by
// server; a click sends one.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: picker

    required property var store
    signal picked(string shortcut, string id)
    // only these emoticons (by id), when given
    property var only: null
    // the stickers to choose from: [{name, stickers: [{id, name, url}]}]
    property var sets: []
    signal stickerPicked(var sticker)
    property bool stickers: false
    readonly property bool tabbed: sets.length > 0
    readonly property int top: tabbed ? 30 : 0
    onTabbedChanged: if (!tabbed) stickers = false
    onAboutToShow: hovered = null

    readonly property var shown: store.emoticons.set.filter(e => e.visible && e.shortcuts.length && (!only || only.includes(e.id)))
    property var hovered: null
    readonly property int columns: 12
    readonly property int cell: 26

    width: columns * cell + 16
    height: top + Math.ceil(shown.length / columns) * cell + 44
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
        // Emoticons | Stickers (as Preferences' Overview | Details)
        Row {
            visible: picker.tabbed
            anchors.horizontalCenter: parent.horizontalCenter
            Repeater {
                model: ["Emoticons", "Stickers"]
                Rectangle {
                    required property string modelData
                    required property int index
                    readonly property bool chosen: picker.stickers === (index === 1)
                    width: tabLabel.implicitWidth + 24
                    height: 22
                    radius: 4
                    border.color: "#8d8d8d"
                    color: chosen ? "#8f8f8f" : "#f6f6f6"
                    Text {
                        id: tabLabel
                        anchors.centerIn: parent
                        text: parent.modelData
                        font.family: Theme.ui; font.pixelSize: 12
                        color: parent.chosen ? "white" : "#222"
                    }
                    MouseArea { anchors.fill: parent; onClicked: { picker.hovered = null; picker.stickers = parent.index === 1 } }
                }
            }
        }
        // (its pictures are loaded only once it is looked at)
        Loader {
            active: picker.stickers && picker.visible
            y: picker.top
            width: parent.width; height: grid.height
            sourceComponent: Flickable {
                clip: true
                contentHeight: all.height
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                Column {
                    id: all
                    width: parent.width
                    Repeater {
                        model: picker.sets
                        Column {
                            id: set
                            required property var modelData
                            Text {
                                x: 4; height: 18
                                width: picker.columns * picker.cell - 8; elide: Text.ElideRight
                                verticalAlignment: Text.AlignVCenter
                                textFormat: Text.PlainText
                                text: set.modelData.name
                                font.family: Theme.ui; font.pixelSize: 11; font.bold: true
                                color: "#717d8b"
                            }
                            Grid {
                                columns: 4
                                Repeater {
                                    model: set.modelData.stickers
                                    Rectangle {
                                        id: one
                                        required property var modelData
                                        width: picker.cell * 3; height: width
                                        radius: 4
                                        color: over.hovered ? "#d9e7f8" : "transparent"
                                        Image {
                                            anchors.centerIn: parent
                                            width: 68; height: 68
                                            fillMode: Image.PreserveAspectFit
                                            asynchronous: true
                                            source: one.modelData.url
                                        }
                                        HoverHandler { id: over; onHoveredChanged: if (hovered) picker.hovered = { name: one.modelData.name, shortcuts: [] } }
                                        MouseArea {
                                            anchors.fill: parent
                                            onClicked: { picker.stickerPicked(one.modelData); picker.close() }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
        Grid {
            id: grid
            y: picker.top
            // (hidden it keeps its place: the popover stays as large)
            opacity: picker.stickers ? 0 : 1
            enabled: !picker.stickers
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
                    HoverHandler { id: hover; enabled: !picker.stickers; onHoveredChanged: if (hovered) picker.hovered = modelData }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: { picker.picked(modelData.shortcuts[0], modelData.id); picker.close() }
                    }
                }
            }
        }
        Rectangle { y: picker.top + grid.height + 6; width: parent.width; height: 1; color: "#e2e2e2" }
        Text {
            y: picker.top + grid.height + 12
            x: 4
            text: picker.hovered ? picker.hovered.name : picker.stickers ? "Stickers" : "Emoticons"
            font.family: Theme.ui; font.pixelSize: 11; font.bold: true
            color: "#444"
        }
        Text {
            y: picker.top + grid.height + 12
            anchors.right: parent.right; anchors.rightMargin: 4
            text: picker.hovered ? picker.hovered.shortcuts.slice(0, 3).join("   ") : ""
            font.family: Theme.ui; font.pixelSize: 11
            color: "#888"
        }
    }
}
