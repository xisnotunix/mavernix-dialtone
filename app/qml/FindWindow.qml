// Edit › Find… (ChatFindPanel.nib, 360 x 107): what to find in the open conversation, Previous and
// Next. Return is Next, Shift-Return Previous.

import QtQuick
import QtQuick.Window

Window {
    id: window

    required property var store
    title: "Find"
    width: 360; height: 107
    minimumWidth: width; maximumWidth: width
    minimumHeight: height; maximumHeight: height
    color: "#ededed"
    onVisibleChanged: if (visible) { field.text = store.findText; store.findSaid = ""; field.start() }

    function find(step) { if (field.text !== "") { store.findText = field.text; store.find(step) } }
    Shortcut { sequence: "Escape"; onActivated: window.close() }
    Shortcut { sequence: "Ctrl+W"; onActivated: window.close() }
    Shortcut { sequence: "Ctrl+F"; onActivated: field.start() }
    Shortcut { sequence: "Ctrl+G"; onActivated: window.find(1) }
    Shortcut { sequence: "Ctrl+Shift+G"; onActivated: window.find(-1) }

    Text { x: 20; y: 21; text: "Find:"; font.family: Theme.ui; font.pixelSize: 13 }
    MacTextBox {
        id: field
        x: 58; y: 17; width: 282
        onTextChanged: window.store.findSaid = ""
        onEntered: shift => window.find(shift ? -1 : 1)
    }
    Text {
        x: 19; y: 71; width: 140
        elide: Text.ElideRight
        text: window.store.findSaid
        font.family: Theme.ui; font.pixelSize: 11
    }
    MacButton { x: 166; y: 67; label: "Previous"; active: field.text !== ""; onClicked: window.find(-1) }
    MacButton { x: 259; y: 67; label: "Next"; main: true; active: field.text !== ""; onClicked: window.find(1) }
}
