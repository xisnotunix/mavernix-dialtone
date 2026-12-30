// Window › Contacts Monitor (ContactsMonitorView.nib, 309 x 341): a small window with the contacts
// who are online, for a corner of the screen. A double click writes to one, a right click opens the
// menu Skype had there. (It asks to stay on top; a Wayland desktop decides that itself.)

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic

Window {
    id: window

    required property var store
    title: "Contacts"
    width: 309; height: 341
    minimumWidth: 180; minimumHeight: 120
    color: "white"
    flags: Qt.Window | Qt.WindowStaysOnTopHint

    // (nothing is worked out while it is closed)
    readonly property var people: visible ? store.friends.filter(f => store.presenceOf(f.id) !== "offline")
        .sort((a, b) => a.name.localeCompare(b.name)) : []
    property string chosen: ""

    function write(user) { store.messagePerson(user); store.showMain() }
    function entriesFor(user) {
        const channel = store.directWith(user)
        return [
            { text: "Call", enabled: channel !== "" && !store.activeCall, action: () => store.startCall(channel) },
            { text: "Instant Message…", action: () => write(user) },
            { text: "Send Files…", enabled: channel !== "", action: () => { write(user); store.sendFileAsked() } },
            "-",
            { text: "Show Profile", action: () => store.showProfile(user) }
        ]
    }
    Shortcut { sequence: "Ctrl+W"; onActivated: window.close() }
    MacMenu { id: menu; parent: window.contentItem; width: 170 }

    ListView {
        id: list
        anchors.fill: parent
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: window.people
        delegate: Rectangle {
            id: line
            required property var modelData
            required property int index
            readonly property bool picked: window.chosen === modelData.id
            readonly property string mood: window.store.moods[modelData.id] ?? ""
            width: list.width; height: 36
            color: picked ? "#3d80df" : index % 2 ? "#f5f7fa" : "white"
            Image {
                x: 6; y: 4; width: 28; height: 28
                source: line.modelData.avatar || window.store.image("PictureContact28")
                sourceSize: Qt.size(56, 56)
                fillMode: Image.PreserveAspectCrop
            }
            Image { x: 41; anchors.verticalCenter: parent.verticalCenter; source: window.store.presenceImage(window.store.presenceOf(line.modelData.id)) }
            Text {
                x: 62; y: line.mood !== "" ? 4 : 11
                width: parent.width - x - 8; elide: Text.ElideRight
                text: line.modelData.name; textFormat: Text.PlainText
                font.family: Theme.ui; font.pixelSize: 12
                color: line.picked ? "white" : "black"
            }
            Text {
                visible: line.mood !== ""
                x: 62; y: 19
                width: parent.width - x - 8; elide: Text.ElideRight
                text: line.mood; textFormat: Text.PlainText
                font.family: Theme.ui; font.pixelSize: 10
                color: line.picked ? "white" : "#8a8a8a"
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => {
                    window.chosen = line.modelData.id
                    if (mouse.button !== Qt.RightButton) return
                    menu.entries = window.entriesFor(line.modelData.id)
                    menu.popupAt(line, mouse.x, mouse.y)
                }
                onDoubleClicked: mouse => { if (mouse.button === Qt.LeftButton) window.write(line.modelData.id) }
            }
        }
    }
}
