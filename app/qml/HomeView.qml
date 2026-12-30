// Skype Home (reference/26): your picture and "Tell your friends what you're up to" — your
// mood, which here is Discord's custom status, set with Return (as Skymu sets it); under it
// your friends' moods, newest first (when a mood changed while Skype is open is known; the
// ones already set have no time), each opening its conversation; and on the right, where
// Skype had its advertisement, its blue panel with the clouds.

import QtQuick

Rectangle {
    id: home

    required property var store
    color: "white"
    readonly property string uiFont: Theme.ui
    readonly property real column: Math.min(320, (width - 50) / 2)

    // a friend's mood as Skype Home listed it
    readonly property var feed: {
        const items = store.friends
            .filter(friend => (store.moods[friend.id] ?? "") !== "")
            .map(friend => ({ friend: friend, mood: store.moods[friend.id], since: store.moodSince[friend.id] ?? 0 }))
        items.sort((a, b) => b.since - a.since || a.friend.name.localeCompare(b.friend.name))
        return items
    }

    function ago(ms) {
        if (!ms) return "via Discord"
        const minutes = Math.floor((Date.now() - ms) / 60000)
        const text = minutes < 1 ? "a moment ago"
            : minutes < 60 ? (minutes === 1 ? "a minute ago" : minutes + " minutes ago")
            : minutes < 120 ? "an hour ago"
            : minutes < 1440 ? Math.floor(minutes / 60) + " hours ago"
            : minutes < 2880 ? "a day ago" : Math.floor(minutes / 1440) + " days ago"
        return text + " via Discord"
    }
    // the times move on while the page is open
    property int tick: 0
    Timer { interval: 60000; running: home.visible; repeat: true; onTriggered: home.tick++ }

    // --- your mood
    Rectangle {
        id: picture
        x: 14; y: 18
        width: 32; height: 32
        border.color: "#b9b9b9"
        Image {
            anchors.fill: parent; anchors.margins: 1
            source: home.store.me?.avatar || home.store.image("PictureContact46")
            fillMode: Image.PreserveAspectCrop
        }
    }
    Rectangle {
        x: picture.x + picture.width + 9
        y: 18
        width: home.width - x - 18
        height: 32
        radius: 4
        border.color: moodField.activeFocus ? "#7aa2d6" : "#c6c6c6"
        TextInput {
            id: moodField
            x: 9
            width: parent.width - 18
            anchors.verticalCenter: parent.verticalCenter
            font.family: home.uiFont; font.pixelSize: 13
            color: "#1e1e1e"
            clip: true
            selectByMouse: true
            maximumLength: 128
            text: home.store.myMood
            onAccepted: {
                home.store.setMood(text)
                focus = false
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                visible: parent.text === "" && !parent.activeFocus
                text: "Tell your friends what you're up to"
                color: "#9a9a9a"
                font: parent.font
            }
        }
    }

    // --- the friends' moods
    Image {
        objectName: "refresh"
        x: 14; y: 70
        source: home.store.extra("HomeRefresh")
        // Discord tells of moods by itself, there is nothing to ask it: the times are counted
        // anew and the list goes back to its newest
        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: { home.tick++; moods.positionViewAtBeginning() } }
    }
    Rectangle { x: 14; y: 94; width: home.column; height: 1; color: "#ececec" }
    ListView {
        id: moods
        x: 14; y: 110
        width: home.column
        height: home.height - y - 10
        clip: true
        spacing: 14
        model: home.feed
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: entry
            required property var modelData
            width: ListView.view.width
            height: mood.y + mood.height + 22
            Rectangle {
                id: avatar
                width: 32; height: 32
                border.color: "#c6c6c6"
                Image {
                    anchors.fill: parent; anchors.margins: 1
                    source: entry.modelData.friend.avatar || home.store.image("PictureContact46")
                    fillMode: Image.PreserveAspectCrop
                }
            }
            Text {
                x: 42; anchors.verticalCenter: avatar.verticalCenter
                width: parent.width - 70
                elide: Text.ElideRight
                text: entry.modelData.friend.name
                font.family: home.uiFont; font.pixelSize: 14
                color: "#1e1e1e"
            }
            Image {
                anchors.right: parent.right
                anchors.verticalCenter: avatar.verticalCenter
                source: home.store.image("ContactsVideo")
            }
            Text {
                id: mood
                y: 43
                width: parent.width
                wrapMode: Text.Wrap
                text: entry.modelData.mood
                font.family: home.uiFont; font.pixelSize: 12
                color: "#1e1e1e"
            }
            Text {
                y: mood.y + mood.height + 8
                text: { home.tick; return home.ago(entry.modelData.since) }
                font.family: home.uiFont; font.pixelSize: 11
                color: "#9a9a9a"
            }
            MouseArea {
                anchors.fill: parent
                onClicked: {
                    const friend = entry.modelData.friend
                    const conversation = home.store.conversations.find(c => c.kind === "direct" && c.recipients[0]?.id === friend.id)
                    if (conversation) home.store.open(conversation.id)
                }
            }
        }
        Text {
            visible: home.feed.length === 0
            width: parent.width
            wrapMode: Text.Wrap
            text: "When your friends tell what they're up to, it shows here."
            font.family: home.uiFont; font.pixelSize: 12
            color: "#9a9a9a"
        }
    }

    // --- Skype's blue panel, where its advertisement was
    Image {
        objectName: "settings"
        // half of it past the panel's edge; Skype's cog, as large and as pale as it was there
        x: panel.x + panel.width - 9; y: 68
        width: 19; height: 19; mipmap: true; opacity: 0.5
        source: home.store.image("NotificationSystemCog")
        MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: home.store.showPreferences() }
    }
    Rectangle {
        id: panel
        x: 14 + home.column + 22
        y: 89
        width: home.width - x - 18
        height: width * 0.84
        color: "#d6f4ff"
        // white clouds along the bottom, as on Skype's own panel
        Repeater {
            model: [[-0.08, 0.80, 0.42], [0.22, 0.86, 0.34], [0.48, 0.78, 0.48], [0.80, 0.84, 0.40]]
            Rectangle {
                required property var modelData
                x: panel.width * modelData[0]
                y: panel.height * modelData[1]
                width: panel.width * modelData[2]
                height: width
                radius: width / 2
                color: "white"
            }
        }
        Image {
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -parent.height * 0.1
            source: home.store.image("SkypeWatermarkLogo-100")
        }
    }
    Text {
        x: panel.x
        y: panel.y + panel.height + 10
        width: panel.width
        wrapMode: Text.Wrap
        text: "Your Discord friends, the classic way."
        font.family: home.uiFont; font.pixelSize: 11
        color: "#9a9a9a"
    }
}
