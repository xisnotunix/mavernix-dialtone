// Skype's Dial Pad (reference/11): a dark panel at the foot of the sidebar, "Dial Pad" on top,
// the number, the keys 1–9 * 0 # with their letters, the red key that rubs out and the
// green one that calls. Here the call goes out on your phone (KDE Connect); Message opens
// a text conversation with the number.

import QtQuick

Rectangle {
    id: pad
    required property var store
    property string number: ""
    width: 190
    height: 262
    color: "#2b2e33"
    radius: 4
    border.color: "#15171a"

    readonly property var keys: [["1", ""], ["2", "ABC"], ["3", "DEF"], ["4", "GHI"], ["5", "JKL"], ["6", "MNO"],
                                 ["7", "PQRS"], ["8", "TUV"], ["9", "WXYZ"], ["*", ""], ["0", "+"], ["#", ""]]

    Text {
        x: 10; y: 6
        text: "Dial Pad"
        font.family: Theme.ui; font.pixelSize: 11; font.bold: true
        color: "#d8dde3"
    }
    Text {
        anchors.right: parent.right; anchors.rightMargin: 8; y: 4
        text: "✕"; font.pixelSize: 12; color: "#9aa3ad"
        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: pad.visible = false }
    }
    // the number
    Rectangle {
        x: 8; y: 24; width: parent.width - 16; height: 26; radius: 3
        color: "#16181b"; border.color: "#0c0d0f"
        TextInput {
            id: field
            anchors.fill: parent; anchors.leftMargin: 8; anchors.rightMargin: 8
            verticalAlignment: TextInput.AlignVCenter
            text: pad.number
            onTextChanged: pad.number = text
            font.family: Theme.ui; font.pixelSize: 15
            color: "white"
            clip: true
            validator: RegularExpressionValidator { regularExpression: /[0-9+*#() -]*/ }
            Keys.onReturnPressed: pad.call()
        }
        Text {
            anchors.verticalCenter: parent.verticalCenter; x: 8
            visible: field.text === ""
            text: phone.bluetooth ? "Calls go through your phone (Bluetooth)"
                : phone.device.id ? "Number for " + phone.device.name : "No phone connected"
            font.family: Theme.ui; font.pixelSize: 10; color: "#6f7780"
        }
    }
    // the keys
    Grid {
        x: 8; y: 58
        columns: 3; spacing: 4
        Repeater {
            model: pad.keys
            Rectangle {
                required property var modelData
                width: 55; height: 30; radius: 4
                gradient: Gradient {
                    GradientStop { position: 0; color: keyArea.pressed ? "#3b3f45" : "#4a4e55" }
                    GradientStop { position: 1; color: keyArea.pressed ? "#2a2d31" : "#34373c" }
                }
                border.color: "#1d1f22"
                Text {
                    x: 12; anchors.verticalCenter: parent.verticalCenter
                    text: modelData[0]
                    font.family: Theme.ui; font.pixelSize: 16; font.bold: true; color: "white"
                }
                Text {
                    anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter
                    text: modelData[1]
                    font.family: Theme.ui; font.pixelSize: 8; color: "#a9b0b8"
                }
                MouseArea { id: keyArea; anchors.fill: parent; onClicked: pad.number += modelData[0] }
            }
        }
    }
    function call() {
        const n = number.trim()
        if (n === "" || !(phone.device.id || phone.bluetooth)) return
        phone.dial(n)
    }
    // rub out, message, call
    Row {
        x: 8; anchors.bottom: parent.bottom; anchors.bottomMargin: 8
        spacing: 4
        Rectangle {
            width: 55; height: 30; radius: 4; color: "#c8352b"; border.color: "#7d1d17"
            Text { anchors.centerIn: parent; text: "⌫"; font.pixelSize: 15; color: "white" }
            MouseArea { anchors.fill: parent; onClicked: pad.number = pad.number.slice(0, -1); onPressAndHold: pad.number = "" }
        }
        Rectangle {
            width: 55; height: 30; radius: 4; color: "#4a6fa5"; border.color: "#2b4166"
            opacity: phone.device.id && pad.number.trim() !== "" ? 1 : 0.4
            Text { anchors.centerIn: parent; text: "SMS"; font.family: Theme.ui; font.pixelSize: 11; font.bold: true; color: "white" }
            MouseArea { anchors.fill: parent; enabled: parent.opacity === 1; onClicked: pad.store.textNumber(pad.number.trim()) }
        }
        Rectangle {
            width: 55; height: 30; radius: 4; color: "#5cb531"; border.color: "#356d1b"
            opacity: (phone.device.id || phone.bluetooth) && pad.number.trim() !== "" ? 1 : 0.4
            Text { anchors.centerIn: parent; text: "✆"; font.pixelSize: 17; color: "white" }
            MouseArea { anchors.fill: parent; enabled: parent.opacity === 1; onClicked: pad.call() }
        }
    }
}
