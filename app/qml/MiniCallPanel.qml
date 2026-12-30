// The call while Skype's window is elsewhere (another app in front, or the window closed to
// the menu bar): a small dark HUD panel on top of everything, the other person's picture or
// video, the name and the time, and the microphone and hang-up buttons. A click on the
// picture brings the window back. Dragged by its title strip.

import QtQuick
import QtQuick.Window
import org.kde.layershell 1.0 as LayerShell

Window {
    id: panel

    required property var store
    // shown while there's a call and the main window isn't in front
    property bool wanted: false
    readonly property var call: store.activeCall
    readonly property var other: {
        if (!call) return null
        const me = store.me?.id
        const ids = call.participants.map(p => p.user).filter(id => id !== me)
        if (ids.length) return store.person(ids[0])
        const c = store.conversation(call.channel)
        return c ? c.recipients[0] : null
    }
    readonly property var theirState: (call?.participants ?? []).find(p => p.user === other?.id)
    readonly property bool video: !!other && !!theirState?.video
                                  && !!store.frames["camera-" + other.id]

    readonly property int gap: 16
    property int fromRight: 0
    property int fromTop: 0
    width: 200 + gap * 2
    height: 19 + 186 + gap * 2
    color: "transparent"
    visible: wanted && !!call
    flags: Qt.FramelessWindowHint
    LayerShell.Window.layer: LayerShell.Window.LayerOverlay
    LayerShell.Window.anchors: LayerShell.Window.AnchorTop | LayerShell.Window.AnchorRight
    LayerShell.Window.keyboardInteractivity: LayerShell.Window.KeyboardInteractivityNone
    LayerShell.Window.exclusionZone: -1
    LayerShell.Window.scope: "dialtone-call"

    // the time on the call
    property double now: Date.now()
    Timer { interval: 1000; repeat: true; running: panel.visible; onTriggered: panel.now = Date.now() }
    function clock() {
        if (!store.callStarted || store.waitingForOthers(call)) return "Calling…"
        const seconds = Math.max(0, Math.floor((now - store.callStarted) / 1000))
        const two = n => (n < 10 ? "0" : "") + n
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" : "") + two(Math.floor(seconds / 60) % 60) + ":" + two(seconds % 60)
    }

    HudPanel {
        x: panel.gap; y: panel.gap
        width: 200
        height: 19 + 186
        store: panel.store
        title: panel.store.title(panel.store.conversation(panel.call?.channel ?? ""))
        onCloseClicked: panel.wanted = false

        MouseArea {
            parent: panel.contentItem
            x: panel.gap + 24; y: panel.gap
            width: 200 - 30; height: 19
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

        // the picture, or their video
        Rectangle {
            x: 8; y: 19 + 8
            width: 184; height: 112
            color: "black"
            border.width: panel.other && panel.store.speaking.includes(panel.other.id) ? 2 : 0
            border.color: "#7fd13b"
            clip: true
            Image {
                anchors.centerIn: parent
                width: panel.video ? parent.width : 96; height: panel.video ? parent.height : 96
                source: panel.video ? panel.store.frames["camera-" + panel.other.id]
                    : (panel.other?.avatar || panel.store.image("PictureContact160"))
                fillMode: panel.video ? Image.PreserveAspectFit : Image.PreserveAspectCrop
                cache: false
            }
            // their microphone off, or their sound too (as on the call's pictures)
            Rectangle {
                objectName: "miniMarks"
                visible: !!panel.theirState?.muted || !!panel.theirState?.deafened
                anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 4
                width: miniMarks.width + 4; height: 22; radius: 4
                color: "#c0000000"
                Row {
                    id: miniMarks
                    anchors.centerIn: parent
                    Item { width: 22; height: 22; Image { anchors.centerIn: parent; source: panel.store.image("CallSmallUnmute") } }
                    Item {
                        visible: !!panel.theirState?.deafened
                        width: 24; height: 22
                        Image { anchors.centerIn: parent; source: panel.store.extra("CallSmallDeafened") }
                    }
                }
            }
            MouseArea { anchors.fill: parent; onClicked: { panel.store.page = "call"; panel.store.showMain() } }
        }
        Text {
            x: 10; y: 19 + 126
            width: 120; elide: Text.ElideRight
            text: panel.other?.name ?? ""
            font.family: Theme.ui; font.pixelSize: 12; font.bold: true; color: "white"
        }
        Text {
            x: 10; y: 19 + 143
            text: panel.clock()
            font.family: Theme.ui; font.pixelSize: 11; color: "#a9b9c6"
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 10
            y: 19 + 130
            // (the buttons of Skype's own call monitor, CallsMonitorView.nib: 24 x 24, 5 apart)
            spacing: 5
            Image {
                visible: !panel.call?.phone
                source: panel.store.image((panel.store.micOff ? "CallMuteButtonOn" : "CallMuteButton") + (muteArea.pressed ? "Down" : ""))
                MouseArea { id: muteArea; anchors.fill: parent; onClicked: panel.store.setMuted(!panel.store.micOff) }
            }
            Image {
                source: panel.store.image("CallMonitorEndButton" + (endArea.pressed ? "Down" : ""))
                MouseArea { id: endArea; anchors.fill: parent; onClicked: panel.store.hangUp() }
            }
        }
    }
}
