// Skype's grey pill button (GenericPill*), dimmed when it can't be used.

import QtQuick

Item {
    id: pill
    required property var store
    property string label
    property bool active: true
    signal clicked()
    implicitWidth: row.implicitWidth
    implicitHeight: 22
    opacity: active ? 1 : 0.55
    readonly property string look: !active ? "Disabled" : area.pressed ? "Down" : ""
    Row {
        id: row
        Image { source: pill.store.image("GenericPillLeft" + (pill.look === "Down" ? "Down" : "")) }
        Image {
            source: pill.store.image("GenericPillMiddle" + (pill.look === "Down" ? "Down" : ""))
            width: Math.max(44, text.implicitWidth + 8); fillMode: Image.Stretch
            Text {
                id: text
                anchors.centerIn: parent
                text: pill.label
                // ThreePartButtonCell: Lucida Grande 13 (reference/vm/fake)
                font.family: Theme.ui; font.pixelSize: 13
                color: "#333"
            }
        }
        Image { source: pill.store.image("GenericPillRight" + (pill.look === "Down" ? "Down" : "")) }
    }
    MouseArea { id: area; anchors.fill: parent; enabled: pill.active; onClicked: pill.clicked() }
}
