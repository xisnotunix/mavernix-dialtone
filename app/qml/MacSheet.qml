// A sheet out of the window's top edge: ContactGroupPanel (320 x 116: a line of text, a field,
// Cancel and OK), or with `asks` false a question in bold with a line under it.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: sheet

    required property var store
    property bool asks: true
    property string label: ""
    property string detail: ""
    property string okText: "OK"
    property alias text: field.text
    property var done: null          // called with the field's text

    function ask(label, text, okText, done) {
        sheet.asks = true
        sheet.label = label; sheet.detail = ""; sheet.okText = okText; sheet.done = done
        field.text = text
        open()
        field.selectAll()
        field.forceActiveFocus()
    }
    function confirm(label, detail, okText, done) {
        sheet.asks = false
        sheet.label = label; sheet.detail = detail; sheet.okText = okText; sheet.done = done
        open()
    }
    function finish() {
        if (asks && field.text.trim() === "") return
        const act = done
        close()
        if (act) act(field.text.trim())
    }

    popupType: Popup.Item
    modal: true
    dim: false
    x: Math.round((parent.width - width) / 2)
    y: 0
    width: asks ? 320 : 420
    height: asks ? 116 : Math.max(124, 50 + more.implicitHeight + 46)
    padding: 0
    closePolicy: Popup.CloseOnEscape
    enter: Transition { NumberAnimation { property: "y"; from: -sheet.height; to: 0; duration: 180; easing.type: Easing.OutQuad } }
    exit: Transition { NumberAnimation { property: "y"; to: -sheet.height; duration: 140 } }
    background: Rectangle { color: "#f0f0f0"; border.color: "#9a9a9a" }
    contentItem: Item {
        Text {
            x: 20; y: 13
            width: parent.width - 40
            wrapMode: Text.Wrap
            text: sheet.label
            font.family: Theme.ui; font.pixelSize: 13; font.bold: !sheet.asks
            color: "#1e1e1e"
        }
        Text {
            id: more
            visible: !sheet.asks
            x: 20; y: 50
            width: parent.width - 40
            wrapMode: Text.Wrap
            text: sheet.detail
            font.family: Theme.ui; font.pixelSize: 11
            color: "#1e1e1e"
        }
        Rectangle {
            visible: sheet.asks
            x: 20; y: 38
            width: parent.width - 40; height: 22
            color: "white"; border.color: field.activeFocus ? "#7aa2d6" : "#a9a9a9"
            TextInput {
                id: field
                anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.ui; font.pixelSize: 13
                maximumLength: 60
                selectByMouse: true
                clip: true
                Keys.onReturnPressed: sheet.finish()
                Keys.onEnterPressed: sheet.finish()
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 17
            spacing: 10
            PillButton { store: sheet.store; label: "Cancel"; onClicked: sheet.close() }
            PillButton { store: sheet.store; label: sheet.okText; active: !sheet.asks || field.text.trim() !== ""; onClicked: sheet.finish() }
        }
    }
}
