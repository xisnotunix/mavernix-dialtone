// How loud one person of the call is, for you only (0 to 200%): Skype's own volume overlay
// (ApplicationVolumePanel.nib, reference/vm/nibs: its icon at 57,41 and eleven dots 86 wide under
// it, on the dark 160-point overlay of the call), set by dragging along the dots or the wheel.
// The middle dot is 100%. A click on the icon mutes them for yourself.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: panel

    required property var store
    property var person: ({})
    property int percent: 100
    property bool muted: false

    function show(who) {
        const now = store.volumeOf(who.id)
        if (!now) return
        person = who
        percent = now.percent
        muted = now.muted
        open()
    }
    function change(next, quiet) {
        next = Math.max(0, Math.min(200, next))
        if (next === percent && quiet === muted) return
        percent = next
        muted = quiet
        store.setVolume(person.id, percent, muted)
    }
    // they left, or the call ended
    Connections {
        target: panel.store
        enabled: panel.visible
        function onActiveCallChanged() { if (!panel.store.volumeOf(panel.person.id)) panel.close() }
    }

    popupType: Popup.Item
    padding: 0
    width: 200; height: 200
    focus: true
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    background: Image { source: panel.store.image("CallOverlayBackground") }
    contentItem: Item {
        focus: true
        Keys.onLeftPressed: panel.change(panel.percent - 5, false)
        Keys.onRightPressed: panel.change(panel.percent + 5, false)
        WheelHandler {
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => { if (event.angleDelta.y) panel.change(panel.percent + (event.angleDelta.y > 0 ? 5 : -5), false) }
        }
        Text {
            x: 28; y: 25; width: 144
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: panel.person.name ?? ""
            font.family: Theme.ui; font.pixelSize: 11
            color: "white"
        }
        Image {
            objectName: "volumeIcon"
            x: 57; y: 41
            source: panel.store.image("AppVolumeOverlayIcon")
            opacity: panel.muted ? 0.35 : 1
            MouseArea { anchors.fill: parent; onClicked: panel.change(panel.percent, !panel.muted) }
        }
        Row {
            x: 57; y: 144
            spacing: 2
            Repeater {
                model: 11
                Image {
                    required property int index
                    source: panel.store.image(!panel.muted && panel.percent > 0 && panel.percent >= index * 20 ? "AppVolumeOverlayDotOn" : "AppVolumeOverlayDotOff")
                }
            }
        }
        MouseArea {
            objectName: "volumeDots"
            x: 47; y: 134; width: 106; height: 26
            // (from the middle of the first dot to the middle of the last, by fives)
            function set(at) { panel.change(Math.round((at - 13) / 80 * 40) * 5, false) }
            onPressed: mouse => set(mouse.x)
            onPositionChanged: mouse => set(mouse.x)
        }
        Text {
            x: 28; y: 159; width: 144
            horizontalAlignment: Text.AlignHCenter
            text: panel.muted ? "Muted" : panel.percent + "%"
            font.family: Theme.ui; font.pixelSize: 11
            color: "#d7d7d7"
        }
    }
}
