// A larger sheet out of the window's toolbar (MacSheet is the one for a question or a name).

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: sheet

    required property var store

    popupType: Popup.Item
    modal: true
    dim: false
    x: Math.round((parent.width - width) / 2)
    y: 0
    padding: 0
    closePolicy: Popup.CloseOnEscape
    enter: Transition { NumberAnimation { property: "y"; from: -sheet.height; to: 0; duration: 200; easing.type: Easing.OutQuad } }
    exit: Transition { NumberAnimation { property: "y"; to: -sheet.height; duration: 160 } }
    background: Rectangle { color: "#ededed"; border.color: "#9a9a9a" }

    component Words: Text {
        font.family: Theme.ui; font.pixelSize: 13
        color: "black"
    }
}
