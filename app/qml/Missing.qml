// Shown instead of the program while the pictures and sounds from Skype 6.1 aren't there yet
// (setup.sh has not been run).
import QtQuick
import QtQuick.Window

Window {
    visible: true
    width: 520
    height: 230
    title: "Dialtone"
    color: "#ededed"
    onClosing: Qt.quit()

    Column {
        anchors.fill: parent
        anchors.margins: 24
        spacing: 12
        Text { text: "Dialtone needs Skype 6.1 for Mac"; font.pixelSize: 16; font.bold: true; color: "#222" }
        Text {
            width: parent.width
            wrapMode: Text.WordWrap
            font.pixelSize: 13
            color: "#333"
            text: "Its pictures, sounds and chat style come from your own copy of Skype 6.1 for Mac (the .dmg), which isn't included. Run this in Dialtone's folder, then start it again:"
        }
        TextEdit { text: "./setup.sh path/to/Skype_6.1.dmg"; readOnly: true; selectByMouse: true; font.family: "monospace"; font.pixelSize: 13; color: "#111" }
        Text { width: parent.width; wrapMode: Text.WrapAnywhere; font.pixelSize: 11; color: "#777"; text: "Folder: " + decodeURIComponent(projectUrl.toString().replace("file://", "")) }
    }
}
