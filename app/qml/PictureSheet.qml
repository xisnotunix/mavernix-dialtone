// A picture pasted into the message field, before it is sent: a sheet out of the window's top
// edge (as MacSheet) with the picture in Skype's thin frame, room for a caption, Cancel and Send.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: sheet

    required property var store
    property string channel: ""
    property string path: ""
    property bool sent: false

    function show(channel, path) {
        sheet.channel = channel; sheet.path = path; sheet.sent = false
        caption.text = ""
        open()
        caption.forceActiveFocus()
    }
    function send() {
        if (sent || path === "") return
        sent = true
        store.sendPicture(channel, path, caption.text.trim())
        close()
    }
    // not sent: its file isn't needed
    onClosed: {
        if (!sent && path !== "") core.dropPicture(path)
        path = ""
    }

    popupType: Popup.Item
    modal: true
    dim: false
    x: Math.round((parent.width - width) / 2)
    y: 0
    width: 420
    height: caption.parent.y + 22 + 16 + 22 + 17
    padding: 0
    closePolicy: Popup.CloseOnEscape
    enter: Transition { NumberAnimation { property: "y"; from: -sheet.height; to: 0; duration: 180; easing.type: Easing.OutQuad } }
    exit: Transition { NumberAnimation { property: "y"; to: -sheet.height; duration: 140 } }
    background: Rectangle { color: "#f0f0f0"; border.color: "#9a9a9a" }
    contentItem: Item {
        Text {
            x: 20; y: 13
            width: parent.width - 40
            elide: Text.ElideRight
            textFormat: Text.PlainText
            text: "Send picture to " + sheet.store.title(sheet.store.conversation(sheet.channel))
            font.family: Theme.ui; font.pixelSize: 13; font.bold: true
            color: "#1e1e1e"
        }
        Rectangle {
            id: frame
            // (as large as it is, within the sheet)
            readonly property real scaled: picture.status !== Image.Ready ? 0
                : Math.min(1, 378 / picture.implicitWidth, Math.max(80, Math.min(240, sheet.parent.height - 200)) / picture.implicitHeight)
            x: Math.round((parent.width - width) / 2); y: 40
            width: Math.max(8, Math.round(picture.implicitWidth * scaled)) + 2
            height: Math.max(8, Math.round(picture.implicitHeight * scaled)) + 2
            color: "white"; border.color: "#a9a9a9"
            Image {
                id: picture
                anchors.fill: parent; anchors.margins: 1
                source: sheet.path === "" ? "" : "file://" + sheet.path
                cache: false
                smooth: true; mipmap: true
            }
        }
        Text {
            id: label
            x: 20; y: frame.y + frame.height + 15
            text: "Caption:"
            font.family: Theme.ui; font.pixelSize: 13
            color: "#1e1e1e"
        }
        Rectangle {
            x: label.x + label.width + 8; y: frame.y + frame.height + 12
            width: parent.width - x - 20; height: 22
            color: "white"; border.color: caption.activeFocus ? "#7aa2d6" : "#a9a9a9"
            TextInput {
                id: caption
                anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.ui; font.pixelSize: 13
                maximumLength: 2000
                selectByMouse: true
                clip: true
                Keys.onReturnPressed: sheet.send()
                Keys.onEnterPressed: sheet.send()
            }
        }
        Row {
            anchors.right: parent.right; anchors.rightMargin: 20
            anchors.bottom: parent.bottom; anchors.bottomMargin: 17
            spacing: 10
            PillButton { store: sheet.store; label: "Cancel"; onClicked: sheet.close() }
            PillButton { store: sheet.store; label: "Send"; onClicked: sheet.send() }
        }
    }
}
