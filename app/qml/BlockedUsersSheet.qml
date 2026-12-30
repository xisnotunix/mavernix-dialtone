// Contacts › Manage Blocked Users… (PrivacyPreferencesBlockedUsersSheet.nib, 391 x 308): the people
// blocked on Discord; the ones selected are unblocked.

import QtQuick
import QtQuick.Controls.Basic

SheetPanel {
    id: sheet

    property var chosen: []
    readonly property var people: store.blocked.slice().sort((a, b) => a.name.localeCompare(b.name))
    width: 391; height: 308
    onAboutToShow: chosen = []

    // one at a time: the core has room for one such change, and the next goes when Discord took it
    property var waiting: []
    function unblock() { waiting = chosen; chosen = []; next() }
    function next() {
        waiting = waiting.filter(id => store.isBlocked(id))
        if (waiting.length) store.block(waiting[0], false)
    }
    Connections { target: sheet.store; function onBlockedChanged() { sheet.next() } }

    contentItem: Item {
        SheetPanel.Words { x: 19; y: 21; text: "Blocked users" }
        SheetPanel.Words { x: 19; y: 46; text: "Select users below to unblock:"; font.pixelSize: 11 }
        Rectangle {
            x: 20; y: 67; width: 351; height: 184
            color: "white"; border.color: "#b4b4b4"
            ListView {
                anchors.fill: parent; anchors.margins: 1
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}
                model: sheet.people
                delegate: Rectangle {
                    id: line
                    required property var modelData
                    readonly property bool picked: sheet.chosen.includes(modelData.id)
                    width: ListView.view.width; height: 19
                    color: picked ? "#3d80df" : "white"
                    SheetPanel.Words {
                        x: 4; y: 2; width: parent.width - 8
                        elide: Text.ElideRight
                        textFormat: Text.PlainText
                        text: line.modelData.name + (line.modelData.username && line.modelData.username !== line.modelData.name ? " (" + line.modelData.username + ")" : "")
                        color: line.picked ? "white" : "black"
                    }
                    MouseArea {
                        anchors.fill: parent
                        onClicked: mouse => {
                            const id = line.modelData.id
                            if (!(mouse.modifiers & (Qt.ControlModifier | Qt.ShiftModifier))) sheet.chosen = [id]
                            else sheet.chosen = line.picked ? sheet.chosen.filter(c => c !== id) : sheet.chosen.concat([id])
                        }
                    }
                }
            }
        }
        MacButton { x: 20; y: 271; width: 100; label: "Unblock"; active: sheet.chosen.length > 0; onClicked: sheet.unblock() }
        MacButton { x: 287; y: 271; width: 84; label: "Done"; main: true; onClicked: sheet.close() }
    }
}
