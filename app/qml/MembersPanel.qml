// A server channel's people, on the right of its conversation: Discord's groups (roles,
// Online, Offline) as the sidebar's section names, each person with picture, presence and
// name (in their role's colour unless that's off). A person opens their profile.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: panel
    required property var store
    required property string channel
    readonly property var server: store.serverChannels[channel]?.server ?? null
    color: "#e3e8ee"
    readonly property string uiFont: Theme.ui

    onChannelChanged: if (channel !== "") store.loadMembers(channel)
    Component.onCompleted: if (channel !== "") store.loadMembers(channel)

    function colorOf(row) {
        if (!store.prefs.roleColors || !server) return "#1f1f1f"
        const role = (server.roles ?? []).find(r => (row.roles ?? []).includes(r[0]))
        return role ? role[1] : "#1f1f1f"
    }

    Rectangle { width: 1; height: parent.height; color: "#a7afb8" }

    Text {
        anchors.centerIn: parent
        visible: (panel.store.members?.rows ?? []).length === 0
        text: "Loading members…"
        font.family: panel.uiFont; font.pixelSize: 11; color: "#7d8794"
    }

    ListView {
        anchors.fill: parent; anchors.leftMargin: 1; anchors.topMargin: 4
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: panel.store.members?.channel === panel.channel ? panel.store.members.rows : []
        delegate: Item {
            required property var modelData
            width: ListView.view.width
            height: modelData.group !== undefined ? 24 : 26
            Text {
                visible: modelData.group !== undefined
                x: 10; anchors.bottom: parent.bottom; anchors.bottomMargin: 3
                text: (modelData.group ?? "").toUpperCase() + (modelData.count ? " — " + modelData.count : "")
                font.family: panel.uiFont; font.pixelSize: 10; font.bold: true
                color: "#717d8b"
            }
            Row {
                visible: !!modelData.user
                x: 10; anchors.verticalCenter: parent.verticalCenter
                spacing: 6
                Rectangle {
                    width: 20; height: 20; radius: 2; color: "#bfe3f6"; clip: true
                    anchors.verticalCenter: parent.verticalCenter
                    Image { anchors.fill: parent; fillMode: Image.PreserveAspectCrop; source: modelData.user?.avatar ?? "" }
                }
                Image {
                    anchors.verticalCenter: parent.verticalCenter
                    source: panel.store.presenceImage(modelData.status ?? "offline")
                }
                Text {
                    anchors.verticalCenter: parent.verticalCenter
                    width: panel.width - 70; elide: Text.ElideRight
                    text: modelData.user?.name ?? ""
                    font.family: panel.uiFont; font.pixelSize: 12
                    color: panel.colorOf(modelData)
                    opacity: (modelData.status ?? "offline") === "offline" ? 0.55 : 1
                }
            }
            MouseArea {
                anchors.fill: parent
                enabled: !!modelData.user
                onClicked: panel.store.showProfile(modelData.user.id, panel.channel)
            }
        }
    }
}
