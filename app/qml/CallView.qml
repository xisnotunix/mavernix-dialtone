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
    // on Discord: not Echo's call, nor the phone's
    readonly property bool discord: !!call && !call.phone && call.channel !== store.echoId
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
    // a group: 220-point pictures side by side, the strip centred above the room for the names.
    // A crowd that would be smaller than 110 so goes in rows, as large as they fit
    readonly property int most: compact ? 150 : 220
    readonly property int room: compact ? height - 96 : height - 160
    readonly property int columns: {
        const n = Math.max(1, others.length)
        const size = c => Math.min(most, Math.floor((width + 1) / c), Math.floor(room / Math.ceil(n / c)))
        if (size(n) >= 110) return n
        let best = n
        for (let c = n - 1; c > 0; c--) if (size(c) > size(best)) best = c
        return best
    }
    readonly property int rows: Math.ceil(Math.max(1, others.length) / columns)
    readonly property int tile: Math.max(24, Math.min(most, Math.floor((width + 1) / columns), Math.floor(room / rows)))
    readonly property int stripY: compact ? Math.floor((height - 56 - rows * tile - 2) / 2)
        : Math.max(0, Math.floor((height - 136 - rows * tile - 2) / 2))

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

    // sharing their screen: a click watches it
    component LiveMark: Rectangle {
        property string user: ""
        visible: !!stage.flags[user]?.streaming
        width: live.implicitWidth + 12; height: 18; radius: 3
        color: "#d93a2b"
        Text { id: live; anchors.centerIn: parent; text: stage.watching === parent.user ? "WATCHING" : "LIVE ▸ Watch"
               font.family: Theme.ui; font.pixelSize: 10; font.bold: true; color: "white" }
    }
    // their microphone off; their sound too (then they hear nobody)
    component OffMarks: Rectangle {
        id: off
        property string user: ""
        readonly property var state: stage.flags[user]
        visible: !!state?.muted || !!state?.deafened
        width: marks.width + 4; height: 26; radius: 4
        color: "#c0000000"
        Row {
            id: marks
            anchors.centerIn: parent
            // (the pictures are 40 wide with a glyph of 16 in the middle)
            Item {
                objectName: "tileMuted"
                width: 24; height: 26
                Image { anchors.centerIn: parent; source: stage.store.image("CallSmallUnmute") }
            }
            Item {
                objectName: "tileDeafened"
                visible: !!off.state?.deafened
                width: 26; height: 26
                Image { anchors.centerIn: parent; source: stage.store.extra("CallSmallDeafened") }
            }
        }
    }
    // the arrow of a person's menu
    component MenuArrow: Canvas {
        width: 7; height: 4
        onPaint: {
            const c = getContext("2d")
            c.fillStyle = "white"
            c.beginPath(); c.moveTo(0, 0); c.lineTo(7, 0); c.lineTo(3.5, 4); c.closePath(); c.fill()
        }
    }
    // a person's menu: Skype's, and how loud they are here (while the core can tell)
    function showPersonMenu(person, item, x, y) {
        if (!person?.id || call?.phone) return
        const now = store.volumeOf(person.id)
        personMenu.entries = store.personEntries(person).concat(now ? ["-",
            { text: "Volume…", action: () => volumePanel.show(person) },
            { text: "Mute for Me", checked: now.muted, action: () => store.setVolume(person.id, now.percent, !now.muted) }] : [])
        personMenu.popupAt(item, x, y)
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
        LiveMark { id: bigLive; user: stage.bigVideo?.id ?? ""; x: 12; y: 12 }
        MouseArea {
            anchors.fill: bigLive
            enabled: bigLive.visible
            cursorShape: Qt.PointingHandCursor
            onClicked: stage.store.watchStream(stage.bigVideo.id)
        }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => stage.showPersonMenu(stage.bigVideo, parent, point.position.x, point.position.y)
        }
        // (the corner on the right is the watermark's)
        OffMarks {
            user: stage.bigVideo?.id ?? ""
            anchors.left: bigNames.right; anchors.leftMargin: 10
            anchors.verticalCenter: bigNames.verticalCenter
        }
        Column {
            id: bigNames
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
        LiveMark { user: tileFrame.person.id ?? ""; anchors.left: parent.left; anchors.top: parent.top; anchors.margins: 6 }
        OffMarks { user: tileFrame.person.id ?? ""; anchors.right: parent.right; anchors.top: parent.top; anchors.margins: 6 }
        TapHandler {
            acceptedButtons: Qt.RightButton
            onTapped: point => stage.showPersonMenu(tileFrame.person, tileFrame, point.position.x, point.position.y)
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
        width: stage.columns * stage.tile + 3; height: stage.rows * stage.tile + 2
        x: Math.floor((stage.width - width) / 2)
        y: stage.stripY
        color: "transparent"
        border.color: stage.rows > 1 ? "transparent" : "#33ffffff"
        Item {
            x: 1; y: 1
            Repeater {
                // (by number: a report comes with every word spoken, and the pictures stay)
                model: stage.single ? 0 : stage.others.length
                Tile {
                    id: groupTile
                    required property int index
                    readonly property int row: Math.floor(index / stage.columns)
                    // the last row, when it isn't full, stands in the middle
                    readonly property int short: row === stage.rows - 1 ? stage.rows * stage.columns - stage.others.length : 0
                    person: stage.others[index] ?? ({})
                    x: (index % stage.columns) * stage.tile + Math.floor(short * stage.tile / 2)
                    y: row * stage.tile
                    width: stage.tile; height: stage.tile
                    border.width: talking ? 2 : 0
                    // CallParticipantPillControl: 28 high, 16 above the bottom, centred
                    // (tiny pictures have only the menu, under the right button)
                    Row {
                        id: pill
                        visible: groupTile.width >= 72
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: parent.height - (groupTile.width < 110 ? 6 : 16) - 28
                        TapHandler {
                            onTapped: stage.showPersonMenu(groupTile.person, pill, 0, pill.height + 1)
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
                            MenuArrow { x: parent.width - 5; y: 12 }
                        }
                        Image { source: stage.store.image("ParticipantPillCallRight") }
                    }
                }
            }
        }
    }

    MacMenu { id: personMenu; parent: stage; width: 180 }
    CallVolumePanel {
        id: volumePanel
        store: stage.store
        parent: stage
        x: Math.floor((stage.width - width) / 2)
        y: Math.floor((stage.height - 56 - height) / 2)
    }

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
            // their menu, as a group's people have it on their pills
            Item {
                id: singleName
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(parent.implicitWidth, parent.width) + 30; height: parent.height
                MenuArrow { visible: !!stage.others[0] && !stage.call?.phone && (nameHover.hovered || personMenu.visible); x: parent.width - 8; y: 13 }
                HoverHandler { id: nameHover }
                TapHandler { onTapped: stage.showPersonMenu(stage.others[0], singleName, 0, singleName.height) }
            }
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
        // (132 x 99, 16 from the corner, by the picture's 302-point box in that shot)
        anchors.right: parent.right; anchors.rightMargin: 16
        anchors.bottom: parent.bottom; anchors.bottomMargin: 56 + 16
        width: stage.compact ? 100 : 132; height: width * 3 / 4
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

    // --- the phone's call put on hold there: Skype's overlay (CallOverlayViews.nib)
    Image {
        objectName: "holdOverlay"
        visible: !!stage.call?.held
        anchors.horizontalCenter: parent.horizontalCenter
        y: Math.floor((parent.height - height) / 2)
        source: stage.store.image("CallOverlayBackground")
        Image { x: 52; y: 52; source: stage.store.image("CallOverlayHold") }
        Text {
            x: 40; y: 129; width: 120
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            text: "Call on hold"
            font.family: Theme.helveticaNeue; font.pixelSize: 14
            color: "#d7d7d7"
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
            // in CallToolbarView.nib's order: the video, the microphone, +, the hang-up; the screen and
            // everyone's sound, which Skype had no buttons for, beside their kin
            // your camera on or off
            // (neither Echo nor the phone has video)
            Image {
                objectName: "cameraButton"
                visible: stage.discord
                source: stage.store.image((stage.call?.camera ? "CallSmallVideoStop" : "CallSmallVideoStart") + (camArea.pressed ? "Down" : ""))
                MouseArea { id: camArea; anchors.fill: parent; onClicked: stage.store.setCamera(!(stage.call?.camera ?? false)) }
                ToolTip.visible: camHover.hovered
                ToolTip.text: stage.call?.camera ? "Stop video" : "Start video"
                HoverHandler { id: camHover }
            }
            // your screen shared or not (the system asks which screen or window)
            Item {
                objectName: "shareButton"
                visible: stage.discord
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
            // the microphone: on, or crossed out while muted
            // (the phone mutes its own)
            Image {
                objectName: "micButton"
                visible: !stage.call?.phone
                source: stage.store.image((stage.store.micOff ? "CallSmallUnmute" : "CallSmallMute") + (micArea.pressed ? "Down" : ""))
                MouseArea { id: micArea; anchors.fill: parent; onClicked: stage.store.setMuted(!stage.store.micOff) }
                ToolTip.visible: micHover.hovered
                ToolTip.text: stage.store.micOff ? "Unmute your microphone" : "Mute your microphone"
                HoverHandler { id: micHover }
            }
            // everyone's sound: on, or crossed out (not for the phone's calls, nor Echo's)
            Image {
                visible: stage.discord
                source: stage.store.extra(stage.call?.deafened ? "CallSmallDeafened" : "CallSmallDeafen")
                opacity: deafArea.pressed ? 0.6 : 1
                MouseArea { id: deafArea; anchors.fill: parent; onClicked: stage.store.setDeafened(!stage.call?.deafened) }
                ToolTip.visible: deafHover.hovered
                ToolTip.text: stage.call?.deafened ? "Turn Sound On" : "Turn Sound Off"
                HoverHandler { id: deafHover }
            }
            // + : people added to this call's conversation (a direct call becomes a group)
            Image {
                id: addButton
                readonly property bool can: stage.discord && !stage.call.guild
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
                ToolTip.text: "Hang Up"
                HoverHandler { id: hangHover }
            }
        }
    }
}
