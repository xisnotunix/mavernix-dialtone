// Skype's own notifications (Preferences › Notifications › "Built-in notifications";
// NotificationWindow.nib, 275×72): a dark HUD panel in a corner of the screen with the
// picture, the name in Helvetica Bold 15 and the message in half-white Lucida Grande 11.
// It stays on top through the layer shell, as the desktop's own panels do, and goes away
// after a few seconds; a click opens the conversation.

import QtQuick
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

Window {
    id: popup

    required property var store
    property var shown: null       // {channel, name, text, avatar}
    signal chosen(string channel)

    // the corner ("topLeft", "topRight", "bottomLeft" or "bottomRight"), with room from the screen's edges
    property string corner: "topRight"
    readonly property int gap: 12

    width: 275 + gap * 2
    height: 72 + gap * 2
    color: "transparent"
    flags: Qt.FramelessWindowHint | Qt.WindowDoesNotAcceptFocus
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: (corner.endsWith("Left") ? LayerShell.Window.AnchorLeft : LayerShell.Window.AnchorRight)
        | (corner.startsWith("bottom") ? LayerShell.Window.AnchorBottom : LayerShell.Window.AnchorTop)
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.scope: "dialtone-notification"

    function show(entry) {
        shown = entry
        visible = true
        hide.restart()
    }

    // how long it stays (longer while testing, to picture it)
    property int stay: 5000
    Timer {
        id: hide
        interval: popup.stay
        onTriggered: if (!hover.hovered) popup.visible = false; else restart()
    }

    HudPanel {
        x: popup.gap; y: popup.gap
        width: 275; height: 72
        store: popup.store

        Rectangle {
            x: 11; y: 11 - 8
            width: 50; height: 50
            color: "#333"
            Image {
                anchors.fill: parent
                source: popup.shown?.avatar || popup.store.image("PictureContact46")
                fillMode: Image.PreserveAspectCrop
            }
        }
        Text {
            x: 68; y: 18 - 8
            width: 198
            elide: Text.ElideRight
            text: popup.shown?.name ?? ""
            font.family: "Helvetica"; font.bold: true; font.pixelSize: 15
            color: "white"
        }
        Text {
            x: 68; y: 40 - 8
            width: 198
            height: 28
            wrapMode: Text.Wrap
            maximumLineCount: 2
            elide: Text.ElideRight
            text: popup.shown?.text ?? ""
            font.family: Theme.ui; font.pixelSize: 11
            color: "#80ffffff"
        }
        Image {
            x: 257; y: 4 - 8 + 8
            source: popup.store.image("NotificationSystemCog")
            opacity: 0.7
            MouseArea { anchors.fill: parent; onClicked: { popup.visible = false; popup.store.showPreferences("notifications") } }
        }
        HoverHandler { id: hover }
        MouseArea {
            anchors.fill: parent
            z: -1
            onClicked: {
                popup.visible = false
                if (popup.shown) popup.chosen(popup.shown.channel)
            }
        }
    }
}
