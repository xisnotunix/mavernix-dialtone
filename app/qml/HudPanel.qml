// Skype's dark HUD panel (the incoming call and its notifications, reference/29), drawn from its
// own nine pieces: Panel{TopLeft,Top,TopRight,Left,Center,Right,BottomLeft,Bottom,BottomRight}.
// With a title, the top is the 19-pt title strip with the close button (PanelCloseButton) and
// the title centred; without, the Alt top pieces, a plain rounded edge.

import QtQuick

Item {
    id: panel

    required property var store
    property string title: ""
    property bool closable: title !== ""
    // the system's own HUD window (NSHUDWindowMask, as the incoming call is on Mac OS X 10.9,
    // reference/vm/fake/incoming-call.png): one even grey at 85%, a lighter 1-point edge,
    // a line under the title, rather than Skype's panel pieces
    property bool system: false
    signal closeClicked()

    readonly property bool titled: title !== ""
    readonly property int topHeight: titled ? 19 : 8
    // where the content goes, under the title strip
    readonly property alias body: inside
    default property alias content: inside.data

    function piece(name) { return store.image("Panel" + name) }

    // the system HUD
    Rectangle {
        visible: panel.system
        anchors.fill: parent
        radius: 4
        color: Qt.rgba(42 / 255, 42 / 255, 42 / 255, 0.85)
        border.color: Qt.rgba(80 / 255, 80 / 255, 80 / 255, 0.87)
        // brighter along the top
        Rectangle { x: 3; width: parent.width - 6; height: 1; color: Qt.rgba(146 / 255, 146 / 255, 146 / 255, 0.92) }
        Rectangle { visible: panel.titled; x: 1; y: 19; width: parent.width - 2; height: 1; color: Qt.rgba(56 / 255, 56 / 255, 56 / 255, 0.85) }
    }

    // the frame
    Row {
        visible: !panel.system
        width: parent.width
        Image { id: tl; source: panel.piece(panel.titled ? "TopLeft" : "TopLeftAlt") }
        Image { source: panel.piece(panel.titled ? "Top" : "TopAlt"); width: panel.width - tl.width - tr.width; height: tl.height; fillMode: Image.Stretch }
        Image { id: tr; source: panel.piece(panel.titled ? "TopRight" : "TopRightAlt") }
    }
    Row {
        visible: !panel.system
        y: tl.height
        Image { source: panel.piece("Left"); height: panel.height - tl.height - bl.height; fillMode: Image.Stretch }
        Image { source: panel.piece("Center"); width: panel.width - 16; height: panel.height - tl.height - bl.height; fillMode: Image.Stretch }
        Image { source: panel.piece("Right"); height: panel.height - tl.height - bl.height; fillMode: Image.Stretch }
    }
    Row {
        visible: !panel.system
        anchors.bottom: parent.bottom
        Image { id: bl; source: panel.piece("BottomLeft") }
        Image { source: panel.piece("Bottom"); width: panel.width - 16; fillMode: Image.Stretch }
        Image { source: panel.piece("BottomRight") }
    }

    Text {
        visible: panel.titled
        anchors.horizontalCenter: parent.horizontalCenter
        // (the system's stands a point to the left)
        anchors.horizontalCenterOffset: panel.system ? -1 : 0
        y: 3
        text: panel.title
        font.family: Theme.ui; font.pixelSize: 11
        color: "#d8d8d8"
    }
    Image {
        visible: panel.closable
        x: panel.system ? 5 : 6; y: 3
        source: panel.piece("CloseButton")
        MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: panel.closeClicked() }
    }

    Item {
        id: inside
        y: panel.topHeight
        width: panel.width
        height: panel.height - panel.topHeight
    }
}
