// The strip under Skype 6's title bar (reference/10, 17, 21): you on the left (picture in a
// frame, presence, name, and under it where Skype said "Add Credit", your Discord status),
// the dial pad phone and the search field on the right. A light grey gradient, as the
// window's own unified toolbar was.

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic

Rectangle {
    id: bar

    required property var store
    property alias searchText: search.text
    signal dialpadClicked()
    function startSearch() { search.forceActiveFocus(); search.selectAll() }

    // reference/vm/fake: the toolbar part of the 68-pt title bar and toolbar is 46 high
    height: 46
    // The title bar runs on into this strip (Skype is in the desktop's joined_tool_bar_apps):
    // Sea Lion's joined title bar ends at #d1d1d1, so the strip goes on from there, as
    // Bandstand's top bar does; lighter, and without the dark line, when the window is behind.
    readonly property bool active: Window.active
    gradient: Gradient {
        GradientStop { position: 0; color: bar.active ? "#d1d1d1" : "#eeeeee" }
        GradientStop { position: 1; color: bar.active ? "#b3b3b3" : "#e0e0e0" }
    }
    Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: bar.active ? "#6a6a6a" : "#a6a6a6" }

    readonly property string uiFont: Theme.ui

    // you: picture, presence (its menu sets your status), name, and "Add Credit" (reference/25)
    Item {
        id: picture
        // SmallAccountView.nib: the picture 32 x 32, no frame (reference/vm/fake)
        x: 9; y: 6
        width: 32; height: 32
        Image {
            anchors.fill: parent
            source: bar.store.me?.avatar || bar.store.image("PictureContact46")
            fillMode: Image.PreserveAspectCrop
        }
        // your picture opens your profile
        MouseArea { anchors.fill: parent; onClicked: bar.store.showProfile(bar.store.me?.id ?? "") }
    }
    Image {
        id: presence
        x: 48; y: 15
        source: bar.store.presenceImage(bar.store.myStatus === "invisible" ? "offline" : bar.store.myStatus)
        MouseArea {
            anchors.fill: parent
            anchors.margins: -4
            onClicked: statusMenu.open()
        }
    }
    Text {
        x: 68
        y: 6
        width: bar.width / 2 - x
        elide: Text.ElideRight
        text: bar.store.me?.name ?? ""
        font.family: bar.uiFont; font.pixelSize: 12
        color: "black"
        style: Text.Raised; styleColor: "#e6e6e6"
    }
    Text {
        x: 69
        y: 24
        text: "Add Credit"
        font.family: bar.uiFont; font.pixelSize: 11
        color: "#333333"
        style: Text.Raised; styleColor: "#e6e6e6"
    }

    // the status menu, as a Mac menu: white, a soft shadow, the row under the pointer in blue
    Popup {
        id: statusMenu
        x: presence.x - 6
        y: presence.y + presence.height + 4
        width: 190
        padding: 4
        background: Rectangle {
            color: "#f7f7f7"
            radius: 5
            border.color: "#b5b5b5"
        }
        contentItem: Column {
            Repeater {
                model: ["online", "idle", "dnd", "invisible", "-", "signout"]
                Rectangle {
                    required property string modelData
                    readonly property bool line: modelData === "-"
                    readonly property bool action: modelData === "signout"
                    width: 182
                    height: line ? 9 : 22
                    Rectangle { visible: parent.line; anchors.centerIn: parent; width: parent.width - 4; height: 1; color: "#d4d4d4" }
                    radius: 3
                    color: itemHover.hovered && !line ? "#3a7bd5" : "transparent"
                    Text {
                        x: 6; anchors.verticalCenter: parent.verticalCenter
                        visible: !parent.line && bar.store.myStatus === parent.modelData
                        text: "✓"
                        font.pixelSize: 11
                        color: itemHover.hovered ? "white" : "#222"
                    }
                    Image {
                        x: 22; anchors.verticalCenter: parent.verticalCenter
                        visible: !parent.line && !parent.action
                        source: visible ? bar.store.presenceImage(parent.modelData === "invisible" ? "offline" : parent.modelData) : ""
                    }
                    Text {
                        x: parent.action ? 22 : 44; anchors.verticalCenter: parent.verticalCenter
                        visible: !parent.line
                        text: parent.action ? "Sign Out" : bar.store.statusTitle(parent.modelData)
                        font.family: bar.uiFont; font.pixelSize: 13
                        color: itemHover.hovered ? "white" : "#1e1e1e"
                    }
                    HoverHandler { id: itemHover }
                    MouseArea {
                        anchors.fill: parent
                        enabled: !parent.line
                        onClicked: {
                            if (parent.action) bar.store.signOut()
                            else bar.store.setStatus(parent.modelData)
                            statusMenu.close()
                        }
                    }
                }
            }
        }
    }

    // the dial pad (calls come later) and search
    Image {
        anchors.right: searchField.left
        anchors.rightMargin: 8
        anchors.verticalCenter: parent.verticalCenter
        source: bar.store.image(dial.pressed ? "ToolbarDialpadButtonDown" : "ToolbarDialpadButton")
        MouseArea { id: dial; anchors.fill: parent; onClicked: bar.dialpadClicked() }
    }
    Rectangle {
        id: searchField
        // the window's search field (reference/vm/fake): 200 x 22, 8 from the right, shaded at the top
        anchors.right: parent.right
        anchors.rightMargin: 8
        y: 11
        width: 200
        height: 22
        radius: 11
        gradient: Gradient {
            GradientStop { position: 0; color: "#dedede" }
            GradientStop { position: 0.14; color: "#f2f2f2" }
            GradientStop { position: 0.3; color: "#f8f8f8" }
            GradientStop { position: 1; color: "#ffffff" }
        }
        border.color: search.activeFocus ? "#6f9ad6" : "#8c8c8c"
        border.width: search.activeFocus ? 2 : 1
        Image { x: 5; y: 4; source: bar.store.extra("SearchFieldGlass") }
        HoverHandler { id: searchHover }
        ToolTip.visible: searchHover.hovered && bar.store.openChannel !== ""
        ToolTip.delay: 800
        ToolTip.text: "Press Return to search this conversation's messages"
        TextInput {
            id: search
            x: 20
            width: parent.width - 32
            anchors.verticalCenter: parent.verticalCenter
            font.family: bar.uiFont; font.pixelSize: 13
            clip: true
            selectByMouse: true
            // Return searches the messages: the open conversation's, or the last one opened
            Keys.onReturnPressed: if (text.trim() !== "") bar.store.searchMessages(text.trim())
            Keys.onEscapePressed: { text = ""; if (bar.store.page === "search") bar.store.page = "conversation" }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.text === ""
                text: "Search"
                color: "#8a8a8a"
                font: parent.font
            }
        }
    }
}
