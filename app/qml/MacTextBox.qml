// Mac OS X's text field (reference/vm/nibs): white, a grey edge darker at the top, the blue glow round
// it while it is written in. One line, or with `lines` several.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: box

    property bool lines: false
    property string hint: ""
    property alias text: field.text
    property alias length: field.length
    signal entered(bool shift)
    function start() { field.forceActiveFocus(); field.selectAll() }

    height: 22
    color: "white"
    border.color: field.activeFocus ? "#799abb" : "#a9a9a9"
    opacity: enabled ? 1 : 0.6
    Rectangle { visible: field.activeFocus; z: -1; anchors.fill: parent; anchors.margins: -3; radius: 3; color: "#a0c1e2" }
    Flickable {
        id: scroller
        anchors.fill: parent; anchors.margins: 3; anchors.leftMargin: 5; anchors.rightMargin: 5
        contentWidth: box.lines ? width : Math.max(width, field.implicitWidth); contentHeight: field.height
        interactive: false
        clip: true
        TextEdit {
            id: field
            width: scroller.contentWidth
            wrapMode: box.lines ? TextEdit.Wrap : TextEdit.NoWrap
            textFormat: TextEdit.PlainText
            font.family: Theme.ui; font.pixelSize: 13
            color: "black"
            selectByMouse: true
            selectionColor: "#b5d5ff"; selectedTextColor: "black"
            Keys.onReturnPressed: event => box.entered(!!(event.modifiers & Qt.ShiftModifier))
            Keys.onEnterPressed: event => box.entered(!!(event.modifiers & Qt.ShiftModifier))
            Keys.onTabPressed: event => { const next = nextItemInFocusChain(true); if (next) next.forceActiveFocus() }
            // the end being written at stays in sight
            onCursorRectangleChanged: {
                const at = cursorRectangle
                scroller.contentX = Math.max(0, at.x < scroller.contentX ? at.x : at.x + 2 > scroller.contentX + scroller.width ? at.x + 2 - scroller.width : scroller.contentX)
                scroller.contentY = Math.max(0, at.y < scroller.contentY ? at.y : at.y + at.height > scroller.contentY + scroller.height ? at.y + at.height - scroller.height : scroller.contentY)
            }
            Text {
                visible: field.text === ""
                width: scroller.width; elide: Text.ElideRight
                text: box.hint
                font: field.font; color: "#808080"
            }
        }
    }
    MouseArea { anchors.fill: parent; z: -1; onPressed: box.start() }
}
