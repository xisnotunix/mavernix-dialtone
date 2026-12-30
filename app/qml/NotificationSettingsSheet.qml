// Conversations › Notification Settings… (ChatNotificationSettings.nib, 566 x 301): notify me, don't,
// or only when named. The words are Skype's; being mentioned is Discord's.

import QtQuick

SheetPanel {
    id: sheet

    property string channel: ""
    property string when: "all"
    property bool read: false
    width: 566; height: 301

    onAboutToShow: {
        channel = store.openChannel
        when = store.notificationsFor(channel)
        words.text = store.notifyRules[channel]?.words ?? ""
        read = store.notifyRules[channel]?.read ?? false
    }
    function finish() {
        store.setNotifyRule(channel, { when: when, words: words.text.replace(/\s+/g, " ").trim(), read: read })
        close()
    }

    // a radio button, blue when chosen
    component Choice: Item {
        id: choice
        required property string value
        required property string label
        readonly property bool on: sheet.when === value
        x: 79; width: line.implicitWidth + 19; height: 18
        Rectangle {
            y: 1; width: 16; height: 16; radius: 8
            border.color: choice.on ? "#66669f" : "#8f8f8f"
            gradient: Gradient {
                GradientStop { position: 0; color: choice.on ? "#dbeffa" : "#ffffff" }
                GradientStop { position: 0.5; color: choice.on ? "#8ac4f9" : "#f0f0f0" }
                GradientStop { position: 1; color: choice.on ? "#c3eeff" : "#efefef" }
            }
            Rectangle { visible: choice.on; anchors.centerIn: parent; width: 6; height: 6; radius: 3; color: "#011832" }
        }
        SheetPanel.Words { id: line; x: 19; y: 1; text: choice.label }
        MouseArea { anchors.fill: parent; onClicked: { sheet.when = choice.value; if (choice.value === "mentions") words.start() } }
    }

    contentItem: Item {
        SheetPanel.Words { x: 19; y: 21; text: "Notification Settings" }
        SheetPanel.Words {
            x: 19; y: 46; width: 528
            wrapMode: Text.Wrap
            lineHeight: 17; lineHeightMode: Text.FixedHeight
            text: "Notifications will alert you when something new happens in this conversation. The conversation will return to the sidebar if you have closed it."
        }
        Choice { y: 97; value: "all"; label: "Notify me" }
        Choice { y: 117; value: "none"; label: "Do not notify me" }
        Choice { y: 137; value: "mentions"; label: "Notify me only if I or these words are mentioned:" }
        MacTextBox {
            id: words
            x: 79; y: 166; width: 467; height: 57
            lines: true
            enabled: sheet.when === "mentions"
            hint: "Enter single words separated by spaces"
            onEntered: sheet.finish()
        }
        Item {
            x: 79; y: 229; width: tick.implicitWidth + 19; height: 18
            Rectangle {
                y: 2; width: 14; height: 14; radius: 3
                border.color: "#959595"
                gradient: Gradient { GradientStop { position: 0; color: "#ffffff" } GradientStop { position: 1; color: "#ececec" } }
                Text { anchors.centerIn: parent; visible: sheet.read; text: "✓"; font.pixelSize: 11; font.bold: true; color: "#202020" }
            }
            SheetPanel.Words { id: tick; x: 19; y: 1; text: "Mark unread messages as read immediately" }
            MouseArea { anchors.fill: parent; onClicked: sheet.read = !sheet.read }
        }
        MacButton { x: 362; y: 261; width: 86; label: "Cancel"; onClicked: sheet.close() }
        MacButton { x: 460; y: 261; width: 86; label: "OK"; main: true; onClicked: sheet.finish() }
    }
}
