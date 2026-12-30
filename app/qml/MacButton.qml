// Mac OS X's push button (reference/vm/nibs/ChatFindPanel-Find.png): white shading to grey, 21 high;
// the one Return presses in blue.

import QtQuick

Rectangle {
    id: button

    property string label
    property bool main: false
    property bool active: true
    signal clicked()

    readonly property bool blue: main && active
    width: 81; height: 21
    radius: 4
    border.color: blue ? "#54549c" : "#969696"
    gradient: Gradient {
        GradientStop { position: 0; color: area.pressed ? (button.blue ? "#8db4e4" : "#d9d9d9") : button.blue ? "#cde1f2" : "#ffffff" }
        GradientStop { position: 0.52; color: area.pressed ? (button.blue ? "#5c94d8" : "#d0d0d0") : button.blue ? "#8bb8ef" : "#f3f3f3" }
        GradientStop { position: 0.54; color: area.pressed ? (button.blue ? "#4f8cd6" : "#c8c8c8") : button.blue ? "#72abef" : "#ececec" }
        GradientStop { position: 1; color: area.pressed ? (button.blue ? "#93bfe2" : "#d2d2d2") : button.blue ? "#bde0f2" : "#f2f2f2" }
    }
    Text {
        anchors.centerIn: parent
        text: button.label
        font.family: Theme.ui; font.pixelSize: 13
        color: button.active ? "black" : "#a0a0a0"
    }
    MouseArea { id: area; anchors.fill: parent; enabled: button.active; onClicked: button.clicked() }
}
