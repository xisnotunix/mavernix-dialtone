// Shown instead of the program while the pictures and sounds from Skype 6.1 aren't there yet
// (setup.sh has not been run).
import QtQuick
import QtQuick.Window

Window {
    visible: true
    width: 520
    height: 250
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
            text: "Its pictures, sounds and chat style come from the Skype 6.1 for Mac disk image, which isn't included. " + (installed ? "Download it (39 MB), run this in a terminal, then start Dialtone again:" : "Run this in Dialtone's folder, then start it again:")
        }
        TextEdit { text: installed ? "dialtone-setup ~/Downloads/Skype_6.1.0.2295.dmg" : "./setup.sh path/to/Skype_6.1.dmg"; readOnly: true; selectByMouse: true; font.family: "monospace"; font.pixelSize: 13; color: "#111" }
        Text {
            text: "<a href='https://web.archive.org/web/20130113152022/http://download.skype.com/macosx/Skype_6.1.0.2295.dmg'>Skype_6.1.0.2295.dmg at the Internet Archive</a>"
            font.pixelSize: 13
            onLinkActivated: link => Qt.openUrlExternally(link)
        }
        Text { visible: !installed; width: parent.width; wrapMode: Text.WrapAnywhere; font.pixelSize: 11; color: "#777"; text: "Folder: " + decodeURIComponent(projectUrl.toString().replace("file://", "")) }
    }
}
