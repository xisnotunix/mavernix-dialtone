// File › Edit Mood Message… (EditMoodWindow.nib, 407 x 171). The mood is Discord's custom status:
// one line of at most 128 characters.

import QtQuick
import QtQuick.Window

Window {
    id: window

    required property var store
    title: "Edit Mood Message"
    width: 407; height: 171
    minimumWidth: width; maximumWidth: width
    minimumHeight: height; maximumHeight: height
    color: "#ededed"
    onVisibleChanged: if (visible) { field.text = store.myMood; field.start() }

    readonly property bool fits: field.text.trim().length <= 128
    function update() {
        if (!fits) return
        store.setMood(field.text.replace(/\s+/g, " ").trim())
        close()
    }
    Shortcut { sequence: "Escape"; onActivated: window.close() }
    Shortcut { sequence: "Ctrl+W"; onActivated: window.close() }

    Text { x: 19; y: 20; text: "Edit your Mood Message"; font.family: Theme.ui; font.pixelSize: 15; font.bold: true }
    MacTextBox { id: field; x: 20; y: 54; width: 367; height: 60; lines: true; onEntered: window.update() }
    Text {
        visible: !window.fits
        x: 20; y: 134
        text: (field.text.trim().length - 128) + " characters too many"
        font.family: Theme.ui; font.pixelSize: 11; color: "#c0392b"
    }
    MacButton { x: 232; y: 130; width: 70; label: "Cancel"; onClicked: window.close() }
    MacButton { x: 314; y: 130; width: 73; label: "Update"; main: true; active: window.fits; onClicked: window.update() }
}
