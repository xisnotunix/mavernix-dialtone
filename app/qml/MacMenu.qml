// A Mavericks menu: white, rounded, the line under the mouse in blue. Drawn from plain
// rectangles and text, as the status menu is: Qt's own Menu and MenuItem left black bars
// over the chat on the real screen.
// entries: [{ text, shortcut?, enabled?, visible?, checked?, icon?, action: function }] or "-" for a line.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: menu

    property var entries: []
    // a column for small pictures, when a line has one
    readonly property bool pictured: entries.some(e => e.icon)
    readonly property var shown: entries.filter(e => e === "-" || e.visible !== false)

    // opens with its top left corner at (x, y) of an item, kept inside the window
    function popupAt(item, x, y) {
        const at = item.mapToItem(parent, x, y)
        menu.x = Math.min(at.x, parent.width - width - 4)
        menu.y = Math.max(4, Math.min(at.y, parent.height - height - 4))
        open()
    }

    popupType: Popup.Item
    padding: 4
    width: 210
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Rectangle {
        color: "#f5f5f5"
        radius: 5
        border.color: "#b8b8b8"
    }
    contentItem: Column {
        Repeater {
            model: menu.shown
            Rectangle {
                id: line
                required property var modelData
                readonly property bool separator: modelData === "-"
                readonly property bool usable: !separator && modelData.enabled !== false
                width: menu.availableWidth
                height: separator ? 9 : 20
                color: usable && hover.hovered ? "#3d80df" : "#f5f5f5"
                Rectangle { visible: line.separator; anchors.centerIn: parent; width: parent.width - 2; height: 1; color: "#d4d4d4" }
                Text {
                    visible: !line.separator && line.modelData.checked === true
                    x: 6; anchors.verticalCenter: parent.verticalCenter
                    text: "✓"
                    font.pixelSize: 12
                    color: hover.hovered && line.usable ? "white" : "#1e1e1e"
                }
                Image {
                    visible: !line.separator && !!line.modelData.icon
                    x: 20; anchors.verticalCenter: parent.verticalCenter
                    source: line.separator ? "" : (line.modelData.icon ?? "")
                }
                Text {
                    visible: !line.separator
                    x: menu.pictured ? 36 : 20; anchors.verticalCenter: parent.verticalCenter
                    text: line.separator ? "" : line.modelData.text
                    font.family: Theme.ui; font.pixelSize: 13
                    color: !line.usable ? "#a8a8a8" : hover.hovered ? "white" : "#1e1e1e"
                }
                Text {
                    visible: !line.separator
                    anchors.right: parent.right; anchors.rightMargin: 12
                    anchors.verticalCenter: parent.verticalCenter
                    text: line.separator ? "" : (line.modelData.shortcut ?? "")
                    font.family: Theme.ui; font.pixelSize: 13
                    color: !line.usable ? "#a8a8a8" : hover.hovered ? "white" : "#6f6f6f"
                }
                HoverHandler { id: hover }
                MouseArea {
                    anchors.fill: parent
                    enabled: line.usable
                    onClicked: {
                        menu.close()
                        line.modelData.action()
                    }
                }
            }
        }
    }
}
