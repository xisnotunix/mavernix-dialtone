// The incoming call (reference/29, IncomingCallMonitorView.nib, 218×294 under its title;
// measured on reference/vm/fake/incoming-call.png): the system's HUD window titled "Incoming
// call", the caller's picture (190×190 on Skype's PanelPictureFrame), the name in white Lucida
// Grande 15, and the red hang-up and green phone buttons (PanelEndButton, PanelAnswerButton).
// It floats on top of everything (layer shell), so a call isn't missed behind windows.

import QtQuick
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

Window {
    id: panel

    required property var store
    // {call, channel, name, avatar, video}
    property var call: null
    signal answer(var call, bool video)
    signal decline(var call)

    readonly property int gap: 16
    // a call on the phone can't be answered here: its buttons are words
    readonly property bool phoneCall: !!call?.phone && !call?.bluetooth
    // where it was dragged to, from the screen's right and top edges
    property int fromRight: 0
    property int fromTop: 0
    width: 218 + gap * 2
    height: 19 + 294 + gap * 2
    color: "transparent"
    visible: call !== null
    flags: Qt.FramelessWindowHint
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.scope: "dialtone-incoming-call"

    // one of Skype's three-part panel buttons: PanelRedButton* or PanelCallButton*
    component PanelButton: Item {
        id: button
        property string kind: "Red"
        property string glyph: ""
        property string label: ""
        signal clicked()
        height: 24
        readonly property string down: area.pressed ? "Down" : ""
        Row {
            anchors.fill: parent
            Image { id: left; source: panel.store.image("Panel" + button.kind + "ButtonLeft" + button.down) }
            Image {
                source: panel.store.image("Panel" + button.kind + "ButtonMiddle" + button.down)
                width: button.width - left.width - right.width
                fillMode: Image.Stretch
            }
            Image { id: right; source: panel.store.image("Panel" + button.kind + "ButtonRight" + button.down) }
        }
        Text {
            anchors.centerIn: parent
            // the green button's left piece carries its phone; the words sit past it
            anchors.horizontalCenterOffset: button.kind === "Call" ? 8 : 0
            text: button.label
            font.family: Theme.ui; font.pixelSize: 12; font.bold: true
            color: "white"
            style: Text.Raised; styleColor: "#40000000"
        }
        MouseArea { id: area; anchors.fill: parent; onClicked: button.clicked() }
    }

    HudPanel {
        x: panel.gap; y: panel.gap
        width: 218
        height: 19 + 294
        store: panel.store
        system: true
        title: "Incoming call"
        onCloseClicked: panel.decline(panel.call)

        // the title strip moves the panel, as a HUD window's did
        MouseArea {
            parent: panel.contentItem
            x: panel.gap + 24; y: panel.gap
            width: 218 - 30; height: 19
            property point grabbed
            cursorShape: Qt.SizeAllCursor
            onPressed: mouse => grabbed = mapToGlobal(mouse.x, mouse.y)
            onPositionChanged: mouse => {
                const now = mapToGlobal(mouse.x, mouse.y)
                panel.fromRight = Math.max(0, panel.fromRight - (now.x - grabbed.x))
                panel.fromTop = Math.max(0, panel.fromTop + (now.y - grabbed.y))
                grabbed = now
                core.placeLayer(panel, panel.fromRight, panel.fromTop)
            }
        }

        // the frame lies under the picture (its middle is a shadow)
        Image {
            x: 9; y: 8
            source: panel.store.image("PanelPictureFrame")
        }
        Image {
            x: 14; y: 13
            width: 190; height: 190
            source: panel.call?.avatar || panel.store.image("PictureContact")
            fillMode: Image.PreserveAspectCrop
        }
        Text {
            // (where the letters stand in incoming-call.png)
            x: 6; y: 219
            width: 206
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: panel.call?.name ?? ""
            // the Regular, as its width there says (76; the Bold is 82), which the Mac's smoothing
            // makes this heavy on a dark ground: the faint outline stands in for that
            font.family: Theme.ui; font.pixelSize: 15
            color: "white"
            style: Text.Outline; styleColor: "#30ffffff"
        }
        // a second call: Skype held the first; Discord can't, so it says what Answer does
        Text {
            objectName: "endsFirst"
            visible: !!panel.store.activeCall && !panel.phoneCall && !(panel.call?.bluetooth && panel.store.activeCall.phone)
            x: 6; y: 239
            width: 206
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: "Answering ends your current call"
            font.family: Theme.ui; font.pixelSize: 11
            color: "#d8d8d8"
        }
        // Decline and Answer, as in IncomingCallMonitorView.nib: the hang-up and the phone
        Image {
            visible: !panel.phoneCall
            x: 8; y: 260
            source: panel.store.image("PanelEndButton" + (declineArea.pressed ? "Down" : ""))
            MouseArea { id: declineArea; anchors.fill: parent; onClicked: panel.decline(panel.call) }
        }
        Image {
            visible: !panel.phoneCall
            x: 112; y: 260
            source: panel.store.image("PanelAnswerButton" + (answerArea.pressed ? "Down" : ""))
            MouseArea { id: answerArea; anchors.fill: parent; onClicked: panel.answer(panel.call, false) }
        }
        // a call on the phone: words, as it can't be answered here
        PanelButton {
            visible: panel.phoneCall
            x: 8; y: 260
            width: 98
            kind: "Red"
            // a call on the phone can't be answered here: it can be dismissed, or its ringing quieted
            label: panel.call?.phone && !panel.call?.bluetooth ? "Dismiss" : "Decline"
            onClicked: panel.decline(panel.call)
        }
        PanelButton {
            visible: panel.phoneCall
            x: 112; y: 260
            width: 98
            kind: "Call"
            label: panel.call?.phone && !panel.call?.bluetooth ? "Mute" : "Answer"
            onClicked: panel.answer(panel.call, false)
        }
    }
}
