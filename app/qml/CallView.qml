// A call, as Skype 6 showed one (reference/12, 22, 23; measured on reference/vm/fake/call.png and
// group-call.png): a dark stage lit by Skype's two blue glows, its watermark in the corner; one
// other person as a 302-point picture in the middle with the name and the time under it; a group
// as a strip of 220-point pictures edge to edge, each with a dark pill of presence and name; the
// one speaking framed in green; and along the bottom, on a 56-point bar, Skype's call buttons:
// the microphone, add people, the red hang-up.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: stage

    required property var store
    // shown above its conversation's chat (reference/31) rather than filling the window
    property bool compact: false
    // the call alone on the whole screen (its own window)
    property bool fullscreen: false
    readonly property var call: store.activeCall
    // the others in the call (or, while it rings, the people being called)
    readonly property var others: {
        if (!call) return []
        const me = store.me?.id
        const ids = call.participants.map(p => p.user).filter(id => id !== me)
        if (ids.length) return ids.map(id => store.person(id))
        const conversation = store.conversation(call.channel)
        return conversation ? conversation.recipients : []
    }
    // the people's flags in the call (camera, screen), by user id
    readonly property var flags: {
        const map = {}
        for (const p of (call?.participants ?? [])) map[p.user] = p
        return map
    }
    readonly property string watching: call?.watching ?? ""
    // one other person with their camera on: they fill the stage, as Skype showed a video call
    readonly property var bigVideo: {
        if (others.length !== 1) return null
        const id = others[0].id
        return flags[id]?.video && store.frames["camera-" + id] ? others[0] : null
    }
    // talking: connected, and someone else is there
    readonly property bool connected: !!call && call.phase === "Connected" && !store.waitingForOthers(call)
    readonly property bool single: others.length <= 1
    // one person: a 302-point box (a 1-point frame round 300) centred on the stage, the name 14
    // under it; it shrinks only when the window is too small for it and the two lines of text
    // (over the chat, reference/31: a 150 box)
    readonly property int box: compact ? Math.max(60, Math.min(150, height - 136))
        : Math.max(100, Math.min(302, height - 232, width - 40))
    readonly property int boxY: compact ? Math.floor((height - 116 - box) / 2)
        : height - box - Math.floor((height - box) / 2)
    // a group: 220-point pictures side by side, the strip centred above the room for the names
    readonly property int tile: Math.max(60, Math.min(compact ? 150 : 220, Math.floor((width + 1) / Math.max(1, others.length)),
                                                      compact ? height - 96 : height - 160))
    readonly property int stripY: compact ? Math.floor((height - 56 - tile - 2) / 2)
        : Math.max(0, Math.floor((height - 136 - tile - 2) / 2))

    color: "black"
    // UnifiedCallViewBackground: CallTopgradient stretched over the top 325 points,
    // CallBottomgradient over the bottom 300 (under the bar)
    Image {
        width: parent.width; height: Math.min(325, Math.round(parent.height * 0.543))
        source: stage.store.image("CallTopgradient")
        fillMode: Image.Stretch
    }
    Image {
        anchors.bottom: parent.bottom
        width: parent.width; height: Math.min(300, Math.round(parent.height * 0.5))
        source: stage.store.image("CallBottomgradient")
        fillMode: Image.Stretch
    }

    // the time on the call, counted here from when it connected
    property double now: Date.now()
    Timer { interval: 1000; repeat: true; running: stage.visible && stage.connected; onTriggered: stage.now = Date.now() }
    function clock() {
        const seconds = Math.max(0, Math.floor((now - store.callStarted) / 1000))
        const two = n => (n < 10 ? "0" : "") + n
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" : "") + two(Math.floor(seconds / 60) % 60) + ":" + two(seconds % 60)
    }

    // --- one person's video over the whole stage, their name and the time at the bottom
    Rectangle {
        visible: !!stage.bigVideo && stage.watching === ""
        anchors.fill: parent
        anchors.bottomMargin: 56
        color: "black"
        border.width: stage.bigVideo && stage.store.speaking.includes(stage.bigVideo.id) ? 3 : 0
        border.color: "#7fd13b"
        Image {
            anchors.fill: parent
            anchors.margins: parent.border.width
            source: stage.bigVideo ? (stage.store.frames["camera-" + stage.bigVideo.id] ?? "") : ""
            fillMode: Image.PreserveAspectFit
            cache: false
        }
        Column {
            x: 16; anchors.bottom: parent.bottom; anchors.bottomMargin: 14
            Text { text: stage.bigVideo?.name ?? ""; font.family: Theme.ui; font.pixelSize: 14; color: "white"; style: Text.Outline; styleColor: "#80000000" }
            Text { text: stage.connected ? stage.clock() : ""; font.family: Theme.ui; font.pixelSize: 12; color: "#dde6ee"; style: Text.Outline; styleColor: "#80000000" }
        }
    }

    // --- the people
    component Tile: Rectangle {
        id: tileFrame
        required property var person
        // the 1-point frame of white at a fifth (BorderView), or green while they talk
        readonly property bool talking: stage.store.speaking.includes(person.id)
        readonly property bool camera: !!stage.flags[person.id]?.video && !!stage.store.frames["camera-" + person.id]
        readonly property bool streaming: !!stage.flags[person.id]?.streaming
        color: camera ? "black" : "#bfe3f6"
        border.width: talking ? 2 : 1
        border.color: talking ? "#7fd13b" : "#33ffffff"
        Image {
            anchors.fill: parent
            anchors.margins: parent.border.width
            visible: !tileFrame.camera
            source: tileFrame.person.avatar ? tileFrame.person.avatar.replace("size=128", "size=512") : stage.store.image("PictureContact160")
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: 512
        }
        Image {
            anchors.fill: parent
            anchors.margins: parent.border.width
            visible: tileFrame.camera
            source: tileFrame.camera ? stage.store.frames["camera-" + tileFrame.person.id] : ""
            fillMode: Image.PreserveAspectCrop
            cache: false
        }
        // sharing their screen: a click watches it
        Rectangle {
            visible: tileFrame.streaming
            anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 6
            width: live.implicitWidth + 12; height: 18; radius: 3
            color: "#d93a2b"
            Text { id: live; anchors.centerIn: parent; text: stage.watching === tileFrame.person.id ? "WATCHING" : "LIVE ▸ Watch"
                   font.family: Theme.ui; font.pixelSize: 10; font.bold: true; color: "white" }
        }
        MouseArea {
            anchors.fill: parent
            enabled: tileFrame.streaming
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: stage.store.watchStream(stage.watching === tileFrame.person.id ? "" : tileFrame.person.id)
        }
    }

    // one person
    Tile {
        visible: !stage.bigVideo && stage.single && !!stage.others[0]
        person: stage.others[0] ?? ({})
        x: Math.floor((stage.width - width) / 2)
        y: stage.boxY
        width: stage.box; height: stage.box
    }
    // a group: the strip (BackgroundView 2 wider than the pictures, its frame white at a fifth)
    Rectangle {
        id: strip
        visible: !stage.bigVideo && !stage.single
        width: stage.others.length * stage.tile + 3; height: stage.tile + 2
        x: Math.floor((stage.width - width) / 2)
        y: stage.stripY
        color: "transparent"
        border.color: "#33ffffff"
        Row {
            x: 1; y: 1
            Repeater {
                model: stage.single ? [] : stage.others
                Tile {
                    id: groupTile
                    required property var modelData
                    person: modelData
                    width: stage.tile; height: stage.tile
                    border.width: talking ? 2 : 0
                    // CallParticipantPillControl: 28 high, 16 above the bottom, centred
                    Row {
                        id: pill
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - 16 - 28
                        TapHandler {
                            onTapped: { personMenu.entries = stage.store.personEntries(groupTile.person); personMenu.popupAt(pill, 0, pill.height + 1) }
                        }
                        Image { source: stage.store.image("ParticipantPillCallLeft") }
                        Image {
                            source: stage.store.image("ParticipantPillCallMiddle")
                            width: Math.min(pillName.implicitWidth, groupTile.width - 60) + 25
                            fillMode: Image.Stretch
                            Image {
                                x: -6; y: 6
                                source: stage.store.presenceImage(stage.store.presenceOf(groupTile.person.id))
                            }
                            Text {
                                id: pillName
                                x: 15; y: 7
                                width: Math.min(implicitWidth, groupTile.width - 60)
                                elide: Text.ElideRight
                                text: groupTile.person.name ?? ""
                                font.family: Theme.ui; font.pixelSize: 12
                                color: "white"
                            }
                            // the person's menu
                            Canvas {
                                x: parent.width - 5; y: 12
                                width: 7; height: 4
                                onPaint: {
                                    const c = getContext("2d")
                                    c.fillStyle = "white"
                                    c.beginPath(); c.moveTo(0, 0); c.lineTo(7, 0); c.lineTo(3.5, 4); c.closePath(); c.fill()
                                }
                            }
                        }
                        Image { source: stage.store.image("ParticipantPillCallRight") }
                    }
                }
            }
        }
    }

    MacMenu { id: personMenu; parent: stage; width: 180 }

    // under one person: their name (Helvetica 16) and the time (12), white; for a group only
    // while it rings or fails
    Column {
        visible: !stage.bigVideo && (stage.single || !stage.connected)
        width: parent.width
        y: stage.single ? stage.boxY + stage.box + 14 : strip.y + strip.height + 14
        // (the two LayerBackedTextFields: 23 and 18 high; Cocoa sets the letters lower than Qt)
        Text {
            width: parent.width
            height: 28
            topPadding: 4
            visible: stage.single
            horizontalAlignment: Text.AlignHCenter
            elide: Text.ElideRight
            text: stage.store.title(stage.store.conversation(stage.call?.channel ?? ""))
            font.family: Theme.helveticaNeue; font.pixelSize: 16
            color: "white"
        }
        Text {
            width: parent.width
            topPadding: 4
            horizontalAlignment: Text.AlignHCenter
            text: {
                if (!stage.call) return ""
                if (stage.call.error) return stage.call.error
                if (stage.connected) return stage.clock()
                return stage.store.waitingForOthers(stage.call) ? "Calling…" : "Connecting…"
            }
            font.family: Theme.helveticaNeue; font.pixelSize: 12
            color: "white"
        }
    }

    // --- a watched screen share, over the people
    Rectangle {
        visible: stage.watching !== ""
        anchors.fill: parent
        anchors.bottomMargin: 56
        color: "black"
        Image {
            anchors.fill: parent
            source: stage.watching ? (stage.store.frames["stream-" + stage.watching] ?? "") : ""
            fillMode: Image.PreserveAspectFit
            cache: false
        }
        Text {
            anchors.centerIn: parent
            visible: !stage.store.frames["stream-" + stage.watching]
            text: "Connecting to " + (stage.store.person(stage.watching)?.name ?? "their") + "'s screen…"
            font.family: Theme.ui; font.pixelSize: 13; color: "#a9b9c6"
        }
        PillButton {
            anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 12
            store: stage.store
            label: "Stop Watching"
            onClicked: stage.store.watchStream("")
        }
    }

    // Skype's watermark stays over the video and the shared screen
    // (WatermarkView: Watermark_small, 115 x 68, in the corner; a larger one on a whole screen)
    Image {
        anchors.right: parent.right
        source: stage.store.image(stage.fullscreen ? "Watermark_medium" : "Watermark_small")
    }

    // --- your own camera, small in the corner (reference/22)
    Rectangle {
        visible: !!stage.call?.camera && !!stage.store.frames["self-self"]
        anchors.right: parent.right; anchors.rightMargin: 14
        anchors.bottom: parent.bottom; anchors.bottomMargin: 56 + 14
        width: stage.compact ? 120 : 176; height: width * 3 / 4
        color: "black"
        border.color: "#60ffffff"
        Image {
            anchors.fill: parent; anchors.margins: 1
            source: stage.store.frames["self-self"] ?? ""
            fillMode: Image.PreserveAspectCrop
            cache: false
            mirror: true
        }
    }

    // --- the call buttons: CallToolbarView, 56 high, CallSmallToolbar stretched across
    Image {
        anchors.bottom: parent.bottom
        width: parent.width
        height: 56
        source: stage.store.image("CallSmallToolbar")
        fillMode: Image.Stretch
        // the conversation under the call, or the call alone in the window
        Image {
            x: 12; y: 16
            visible: !stage.fullscreen
            source: stage.store.image((stage.compact ? "CallSmallSidebarClose" : "CallSmallSidebarOpen") + (sizeArea.pressed ? "Down" : ""))
            MouseArea {
                id: sizeArea
                anchors.fill: parent
                onClicked: stage.store.page = stage.compact ? "call" : "conversation"
            }
            ToolTip.visible: sizeHover.hovered
            ToolTip.text: stage.compact ? "Hide the conversation" : "Show the conversation"
            HoverHandler { id: sizeHover }
        }
        // the call on the whole screen
        Image {
            anchors.right: parent.right; anchors.rightMargin: 12
            y: 16
            source: stage.store.image((stage.fullscreen ? "CallSmallFullscreenExit" : "CallSmallFullscreenEnter") + (fullArea.pressed ? "Down" : ""))
            MouseArea { id: fullArea; anchors.fill: parent; onClicked: stage.store.callFullscreen = !stage.fullscreen }
            ToolTip.visible: fullHover.hovered
            ToolTip.text: stage.fullscreen ? "Exit Full Screen" : "Full Screen"
            HoverHandler { id: fullHover }
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            y: 13
            spacing: 6
            // the microphone: on, or crossed out while muted
            Image {
                source: stage.store.image((stage.call?.muted ? "CallSmallUnmute" : "CallSmallMute") + (micArea.pressed ? "Down" : ""))
                MouseArea { id: micArea; anchors.fill: parent; onClicked: stage.store.setMuted(!(stage.call?.muted ?? false)) }
                ToolTip.visible: micHover.hovered
                ToolTip.text: stage.call?.muted ? "Unmute" : "Mute"
                HoverHandler { id: micHover }
            }
            // your camera on or off
            Image {
                source: stage.store.image((stage.call?.camera ? "CallSmallVideoStop" : "CallSmallVideoStart") + (camArea.pressed ? "Down" : ""))
                MouseArea { id: camArea; anchors.fill: parent; onClicked: stage.store.setCamera(!(stage.call?.camera ?? false)) }
                ToolTip.visible: camHover.hovered
                ToolTip.text: stage.call?.camera ? "Stop My Video" : "Start My Video"
                HoverHandler { id: camHover }
            }
            // your screen shared or not (the system asks which screen or window)
            Item {
                width: 40; height: 32
                Image {
                    anchors.centerIn: parent
                    source: stage.store.extra(stage.store.sharing ? "CallShareScreenOn" : "CallShareScreen")
                    opacity: shareArea.pressed ? 0.6 : 1
                }
                MouseArea { id: shareArea; anchors.fill: parent; onClicked: stage.store.setSharing(!stage.store.sharing) }
                ToolTip.visible: shareHover.hovered
                ToolTip.text: stage.store.sharing ? "Stop Sharing Screen" : "Share Screen…"
                HoverHandler { id: shareHover }
            }
            // + : people added to this call's conversation (a direct call becomes a group)
            Image {
                id: addButton
                readonly property bool can: !!stage.call && !stage.call.guild
                source: stage.store.image("CallSmallAdd" + (addArea.pressed ? "Down" : ""))
                opacity: can ? 1 : 0.4
                MouseArea { id: addArea; anchors.fill: parent; enabled: addButton.can; onClicked: callPeople.open() }
                ToolTip.visible: addHover.hovered && !callPeople.visible
                ToolTip.text: "Add people"
                HoverHandler { id: addHover }
                AddPeoplePopover {
                    id: callPeople
                    store: stage.store
                    channel: stage.call?.channel ?? ""
                    x: addButton.width / 2 - width + 34
                    y: -height - 14
                }
            }
            Image {
                source: stage.store.image("CallSmallHangup" + (hangArea.pressed ? "Down" : ""))
                MouseArea { id: hangArea; anchors.fill: parent; onClicked: stage.store.hangUp() }
                ToolTip.visible: hangHover.hovered
                ToolTip.text: "Hang up"
                HoverHandler { id: hangHover }
            }
        }
    }
}
