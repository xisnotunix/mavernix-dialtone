// Skype › Preferences (reference/28, PreferencesWindow.nib): a toolbar of panes — General,
// Privacy, Calls, Messaging, Notifications, Audio/Video, Advanced — and the window titled with
// the chosen one. Notifications works as Skype's did: Overview (visual notifications, built-in
// or the Notification Center, their corner; which sounds play). The other panes say what they
// will hold until their settings mean something for Discord.

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic

Window {
    id: window

    required property var store
    property string pane: "notifications"
    property string tab: "overview"

    readonly property var panes: [
        { id: "general", title: "General", icon: store.extra("PrefsGeneral") },
        { id: "privacy", title: "Privacy", icon: projectUrl + "assets/icons/PrivacyPreferences_32x32.png" },
        { id: "calls", title: "Calls", icon: store.image("PrefsIconCalls") },
        { id: "messaging", title: "Messaging", icon: store.image("PrefsIconMessages") },
        { id: "notifications", title: "Notifications", icon: store.image("PrefsIconAlerts") },
        { id: "av", title: "Audio/Video", icon: store.image("PrefsIconAV") },
        { id: "advanced", title: "Advanced", icon: store.extra("PrefsAdvanced") },
    ]
    readonly property var current: panes.find(p => p.id === pane) ?? (pane === "about" ? { id: "about", title: ("About " + window.store.appName) } : panes[0])

    title: current.title
    width: 600
    height: 420
    minimumWidth: 600
    maximumWidth: 600
    color: "#ececec"
    readonly property string uiFont: Theme.ui

    // --- the toolbar
    Rectangle {
        id: toolbar
        width: parent.width
        height: 58
        readonly property bool active: Window.active
        gradient: Gradient {
            GradientStop { position: 0; color: toolbar.active ? "#d1d1d1" : "#eeeeee" }
            GradientStop { position: 1; color: toolbar.active ? "#c2c2c2" : "#e0e0e0" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#8e8e8e" }
        Row {
            x: 4
            height: parent.height
            Repeater {
                model: window.panes
                Rectangle {
                    required property var modelData
                    readonly property bool chosen: window.pane === modelData.id
                    width: Math.max(56, label.implicitWidth + 12)
                    height: toolbar.height - 1
                    color: chosen ? "#00000022" : "transparent"
                    Rectangle { visible: parent.chosen; width: 1; height: parent.height; color: "#00000030" }
                    Rectangle { visible: parent.chosen; anchors.right: parent.right; width: 1; height: parent.height; color: "#00000030" }
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 5
                        width: 32; height: 32
                        source: modelData.icon
                        sourceSize: Qt.size(64, 64)
                    }
                    Text {
                        id: label
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 40
                        text: modelData.title
                        font.family: window.uiFont; font.pixelSize: 11
                        color: "#2a2a2a"
                    }
                    MouseArea { anchors.fill: parent; onClicked: window.pane = modelData.id }
                }
            }
        }
    }

    MacMenu { id: picker; parent: window.contentItem }
    // Skype's sounds, by its own names for them
    readonly property var sounds: ["Authorisation Request Received", "Busy", "Call Error 1", "Call Error 2", "Call Waiting", "Connection",
        "Contact Available", "Contact Unavailable", "Contacts Received", "File Transfer Complete", "File Transfer Failed",
        "First Message Received", "Hangup", "Hold Call", "Incoming Call", "Incoming File Transfer", "Login", "Logout",
        "Message Received", "Message Sent", "New User", "Outgoing Call", "Remote Hangup", "Resume Call", "Touch Tone Dial Up", "TripleBeep", "Voicemail"]
    function soundTitle(name) { return { "Login": "Sign In", "Logout": "Sign Out", "Hangup": "Hang Up", "Remote Hangup": "Remote Hang Up" }[name] ?? name }

    // a Mac check box: a small white rounded square, a check when on
    component Check: Item {
        id: check
        property string text
        property bool checked: false
        property bool active: true
        signal toggled(bool on)
        implicitWidth: line.implicitWidth
        implicitHeight: 18
        opacity: active ? 1 : 0.45
        Row {
            id: line
            spacing: 6
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                width: 14; height: 14
                radius: 3
                anchors.verticalCenter: parent.verticalCenter
                border.color: "#8a8a8a"
                gradient: Gradient {
                    GradientStop { position: 0; color: "#ffffff" }
                    GradientStop { position: 1; color: "#e6e6e6" }
                }
                Text { anchors.centerIn: parent; visible: check.checked; text: "✓"; font.pixelSize: 11; font.bold: true; color: "#202020" }
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: check.text
                font.family: window.uiFont; font.pixelSize: 13
                color: "#1e1e1e"
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: check.active
            onClicked: check.toggled(!check.checked)
        }
    }

    // an action written as a blue link, as Skype's preferences had them
    component PillButtonLink: Text {
        signal clicked()
        font.family: window.uiFont; font.pixelSize: 12
        color: "#2a6fc9"
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    // a pop-up menu, as a Mac one: white, rounded, the arrows on the right
    component PopUp: ComboBox {
        id: combo
        implicitWidth: 190
        implicitHeight: 22
        font.family: window.uiFont
        font.pixelSize: 12
        background: Rectangle {
            radius: 4
            border.color: "#9a9a9a"
            gradient: Gradient {
                GradientStop { position: 0; color: "#ffffff" }
                GradientStop { position: 1; color: "#ececec" }
            }
        }
        indicator: Text {
            x: combo.width - width - 7
            anchors.verticalCenter: parent.verticalCenter
            text: "⬍"
            font.pixelSize: 11
            color: "#444"
        }
    }

    // --- the panes
    Item {
        y: toolbar.height
        width: parent.width
        height: parent.height - y

        // Notifications (reference/28)
        Item {
            anchors.fill: parent
            visible: window.pane === "notifications"

            // Overview | Details
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 14
                z: 2
                Repeater {
                    model: [{ id: "overview", title: "Overview" }, { id: "details", title: "Details" }]
                    Rectangle {
                        required property var modelData
                        required property int index
                        readonly property bool chosen: window.tab === modelData.id
                        width: tabLabel.implicitWidth + 24
                        height: 22
                        radius: 4
                        border.color: "#8d8d8d"
                        color: chosen ? "#8f8f8f" : "#f6f6f6"
                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: modelData.title
                            font.family: window.uiFont; font.pixelSize: 12
                            color: parent.chosen ? "white" : "#222"
                        }
                        MouseArea { anchors.fill: parent; onClicked: window.tab = modelData.id }
                    }
                }
            }
            Rectangle {
                x: 18; y: 25
                width: parent.width - 36
                height: parent.height - y - 18
                radius: 5
                color: "#e3e3e3"
                border.color: "#c2c2c2"

                Column {
                    visible: window.tab === "overview"
                    x: 110; y: 24
                    spacing: 9
                    Check {
                        text: "Display visual notifications"
                        checked: window.store.prefs.notifyVisual
                        onToggled: on => window.store.prefs.notifyVisual = on
                    }
                    Row {
                        x: 22; spacing: 8
                        Text { width: 54; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: "Using:"; font.family: window.uiFont; font.pixelSize: 13 }
                        PopUp {
                            enabled: window.store.prefs.notifyVisual
                            model: ["Built-in notifications", "Notification Center"]
                            currentIndex: window.store.prefs.notifyUsing === "center" ? 1 : 0
                            onActivated: index => window.store.prefs.notifyUsing = index === 1 ? "center" : "builtin"
                        }
                    }
                    Row {
                        x: 22; spacing: 8
                        Text { width: 54; horizontalAlignment: Text.AlignRight; anchors.verticalCenter: parent.verticalCenter; text: "Position:"; font.family: window.uiFont; font.pixelSize: 13 }
                        PopUp {
                            enabled: window.store.prefs.notifyVisual && window.store.prefs.notifyUsing !== "center"
                            model: ["Top Right", "Bottom Right"]
                            currentIndex: window.store.prefs.notifyPosition === "bottomRight" ? 1 : 0
                            onActivated: index => window.store.prefs.notifyPosition = index === 1 ? "bottomRight" : "topRight"
                        }
                    }
                    Item { width: 1; height: 6 }
                    Check {
                        text: "Play sounds related to calls"
                        checked: window.store.prefs.soundCalls
                        onToggled: on => window.store.prefs.soundCalls = on
                    }
                    Check {
                        text: "Play sounds related to messages"
                        checked: window.store.prefs.soundMessages
                        onToggled: on => window.store.prefs.soundMessages = on
                    }
                    Check {
                        text: "Play sounds related to contact availability"
                        checked: window.store.prefs.soundAvailability
                        onToggled: on => window.store.prefs.soundAvailability = on
                    }
                }
                // Details (AlertsPreferencesView.nib, reference/vm/06-prefs-5b): what one event does
                Item {
                    id: details
                    visible: window.tab === "details"
                    anchors.fill: parent
                    property string chosen: "signIn"
                    readonly property var state: { window.store.eventChanges; return window.store.eventState(chosen) }
                    function change(what) { window.store.changeEvent(chosen, what) }
                    readonly property string horn: window.store.image("PlaySound")

                    component Pop: Rectangle {
                        id: pop
                        property string label
                        property string icon: ""
                        signal pressed()
                        width: 244; height: 21
                        radius: 4
                        border.color: "#9a9a9a"
                        opacity: enabled ? 1 : 0.5
                        gradient: Gradient {
                            GradientStop { position: 0; color: "#ffffff" }
                            GradientStop { position: 1; color: "#ececec" }
                        }
                        Image { visible: pop.icon !== ""; x: 7; anchors.verticalCenter: parent.verticalCenter; source: pop.icon }
                        Text {
                            x: pop.icon !== "" ? 24 : 8; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 20; elide: Text.ElideRight
                            text: pop.label
                            font.family: window.uiFont; font.pixelSize: 13
                        }
                        Text { x: parent.width - width - 7; anchors.verticalCenter: parent.verticalCenter; text: "⬍"; font.pixelSize: 11; color: "#444" }
                        MouseArea { anchors.fill: parent; onClicked: pop.pressed() }
                    }
                    component Horn: Image {
                        signal pressed()
                        source: details.horn
                        MouseArea { anchors.fill: parent; anchors.margins: -3; onClicked: parent.pressed() }
                    }

                    Text { x: 23; width: 130; y: 32; horizontalAlignment: Text.AlignRight; text: "Event:"; font.family: window.uiFont; font.pixelSize: 13 }
                    Pop {
                        id: eventPop
                        x: 158; y: 29
                        label: details.state.title
                        icon: details.state.play ? details.horn : ""
                        onPressed: {
                            picker.width = 270
                            picker.entries = window.store.events.map(e => e === "-" ? "-" : {
                                text: e.title, checked: e.id === details.chosen,
                                icon: window.store.eventState(e.id).play ? details.horn : window.store.image("PlaySoundEmpty"),
                                action: () => details.chosen = e.id })
                            picker.popupAt(eventPop, -20, -8)
                        }
                    }

                    Horn { x: 40; y: 73; onPressed: window.store.play(details.state.sound) }
                    Check { x: 58; y: 71; text: "Play sound:"; checked: details.state.play; onToggled: on => details.change({ play: on }) }
                    Pop {
                        id: soundPop
                        x: 158; y: 70
                        enabled: details.state.play
                        label: window.soundTitle(details.state.sound)
                        onPressed: {
                            picker.width = 270
                            picker.entries = window.sounds.map(s => ({ text: window.soundTitle(s), checked: s === details.state.sound,
                                action: () => { details.change({ sound: s }); window.store.play(s) } }))
                            picker.popupAt(soundPop, -20, -8)
                        }
                    }
                    Check {
                        x: 426; y: 71; text: "Repeat"
                        active: details.state.play && !!details.state.repeats
                        checked: details.state.repeat && !!details.state.repeats
                        onToggled: on => details.change({ repeat: on })
                    }
                    Check { x: 58; y: 95; text: "Bounce icon in the Dock"; checked: details.state.bounce; onToggled: on => details.change({ bounce: on }) }
                    Check {
                        x: 426; y: 95; text: "Repeat"
                        active: details.state.bounce; checked: details.state.bounceRepeat
                        onToggled: on => details.change({ bounceRepeat: on })
                    }
                    Horn { x: 40; y: 121; onPressed: core.speak(details.state.says.replace("@", window.store.me?.name ?? "")) }
                    Check { x: 58; y: 119; text: "Speak text:"; checked: details.state.speak; onToggled: on => details.change({ speak: on }) }
                    Rectangle {
                        x: 158; y: 117
                        width: 244; height: 22
                        color: "white"; border.color: words.activeFocus ? "#7aa2d6" : "#b5b5b5"
                        TextInput {
                            id: words
                            anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                            verticalAlignment: TextInput.AlignVCenter
                            enabled: details.state.speak
                            color: enabled ? "#1e1e1e" : "#a0a0a0"
                            text: details.state.says
                            maximumLength: 200
                            selectByMouse: true
                            clip: true
                            font.family: window.uiFont; font.pixelSize: 13
                            onTextEdited: details.change({ says: text })
                        }
                    }
                    Check {
                        x: 58; y: 143; text: "Display built-in visual notification"
                        active: details.state.showable && window.store.prefs.notifyVisual
                        checked: details.state.visual
                        onToggled: on => details.change({ visual: on })
                    }
                }
            }
        }

        // a pane's settings in Skype's light grey box
        component Box: Rectangle {
            x: 18; y: 16
            width: parent.width - 36
            height: parent.height - y - 18
            radius: 5
            color: "#e3e3e3"
            border.color: "#c2c2c2"
        }
        component Label: Text {
            width: 150
            horizontalAlignment: Text.AlignRight
            font.family: window.uiFont; font.pixelSize: 13
            color: "#1e1e1e"
        }
        component Note: Text {
            font.family: window.uiFont; font.pixelSize: 11
            color: "#6f6f6f"
            wrapMode: Text.Wrap
        }

        // General
        Item {
            anchors.fill: parent
            visible: window.pane === "general"
            Box {
                Column {
                    x: 40; y: 22
                    spacing: 10
                    Check {
                        id: startup
                        text: ("Start " + window.store.appName + " when the computer starts")
                        checked: core.autostart()
                        onToggled: on => { core.setAutostart(on); checked = core.autostart() }
                    }
                    Check {
                        text: ("Show " + window.store.appName + " in the menu bar")
                        checked: window.store.prefs.showInMenuBar
                        onToggled: on => window.store.prefs.showInMenuBar = on
                    }
                    Check {
                        x: 20
                        text: ("Keep " + window.store.appName + " running when its window closes")
                        active: window.store.prefs.showInMenuBar
                        checked: window.store.prefs.keepInMenuBar
                        onToggled: on => window.store.prefs.keepInMenuBar = on
                    }
                    Check {
                        text: ("Show " + window.store.appName + " Home when " + window.store.appName + " starts")
                        checked: window.store.prefs.openHomeOnStart
                        onToggled: on => window.store.prefs.openHomeOnStart = on
                    }
                    Check {
                        text: "Use Skype's name and icon"
                        active: typeof skypeBuild === "undefined" || !skypeBuild
                        checked: window.store.skypeNamed
                        onToggled: on => window.store.prefs.skypeName = on
                    }
                    Item { width: 1; height: 6 }
                    Note { width: 400; text: "Signed in to Discord as " + (window.store.me ? window.store.me.username ?? window.store.me.name : "nobody") + "." }
                    PillButtonLink { text: "Sign Out"; onClicked: window.store.signOut() }
                }
            }
        }

        // Privacy: Discord's own settings, and what this Skype tells others
        Item {
            anchors.fill: parent
            visible: window.pane === "privacy"
            onVisibleChanged: if (visible) core.send({ cmd: "privacy" })
            readonly property var privacy: window.store.privacy
            Box {
                Column {
                    x: 40; y: 16
                    spacing: 8
                    Text { text: "Who can write to you"; font.family: window.uiFont; font.pixelSize: 12; font.bold: true; color: "#444" }
                    Check {
                        text: "Allow messages from server members"
                        active: !!window.store.privacy && !window.store.privacy.pending
                        checked: window.store.privacy?.allow_dms ?? false
                        onToggled: on => core.send({ cmd: "privacy", key: "allow_dms", value: on })
                    }
                    Check {
                        text: "Filter message requests from people you may not know"
                        active: !!window.store.privacy && !window.store.privacy.pending
                        checked: window.store.privacy?.filter_requests ?? false
                        onToggled: on => core.send({ cmd: "privacy", key: "filter_requests", value: on })
                    }
                    Item { width: 1; height: 4 }
                    Text { text: "Who can send you contact requests"; font.family: window.uiFont; font.pixelSize: 12; font.bold: true; color: "#444" }
                    Row {
                        spacing: 16
                        Check {
                            text: "Everyone"
                            active: !!window.store.privacy
                            checked: window.store.privacy?.everyone ?? false
                            onToggled: on => core.send({ cmd: "privacy", key: "everyone", value: on })
                        }
                        Check {
                            text: "Friends of friends"
                            active: !!window.store.privacy
                            checked: window.store.privacy?.friends_of_friends ?? false
                            onToggled: on => core.send({ cmd: "privacy", key: "friends_of_friends", value: on })
                        }
                        Check {
                            text: "Server members"
                            active: !!window.store.privacy
                            checked: window.store.privacy?.server_members ?? false
                            onToggled: on => core.send({ cmd: "privacy", key: "server_members", value: on })
                        }
                    }
                    Item { width: 1; height: 4 }
                    Text { text: "What others see"; font.family: window.uiFont; font.pixelSize: 12; font.bold: true; color: "#444" }
                    Check {
                        text: "Show when I'm typing"
                        checked: window.store.prefs.sendTyping
                        onToggled: on => window.store.prefs.sendTyping = on
                    }
                    Check {
                        text: "Mark messages as read on my other devices when I see them"
                        checked: window.store.prefs.sendReadReceipts
                        onToggled: on => window.store.prefs.sendReadReceipts = on
                    }
                    Note {
                        width: 420
                        visible: !window.store.privacy || !!window.store.privacy.error
                        text: window.store.privacy?.error ?? "Asking Discord for your settings…"
                    }
                }
            }
        }

        // Calls
        Item {
            anchors.fill: parent
            visible: window.pane === "calls"
            Box {
                Column {
                    x: 40; y: 22
                    spacing: 10
                    Check {
                        text: "Show the Incoming Call panel"
                        checked: window.store.prefs.incomingPanel
                        onToggled: on => window.store.prefs.incomingPanel = on
                    }
                    Check {
                        text: "Answer incoming calls automatically"
                        checked: window.store.prefs.autoAnswer
                        onToggled: on => window.store.prefs.autoAnswer = on
                    }
                    Check {
                        text: ("Show the call in a small window when " + window.store.appName + " is in the background")
                        checked: window.store.prefs.miniCall
                        onToggled: on => window.store.prefs.miniCall = on
                    }
                    Check {
                        text: "Play the ringing tone while calling"
                        checked: window.store.prefs.ringback
                        onToggled: on => window.store.prefs.ringback = on
                    }
                    Check {
                        text: "Play sounds related to calls"
                        checked: window.store.prefs.soundCalls
                        onToggled: on => window.store.prefs.soundCalls = on
                    }
                    Item { width: 1; height: 6 }
                    Note { width: 420; text: "Calls ring the people of a conversation. A server's voice channel is joined, not rung." }
                    PillButtonLink { text: "Call the Echo / Sound Test Service…"; onClicked: { window.store.open(window.store.echoId); window.store.showMain() } }
                }
            }
        }

        // Messaging
        Item {
            anchors.fill: parent
            visible: window.pane === "messaging"
            Box {
                Column {
                    x: 40; y: 22
                    spacing: 10
                    Check {
                        text: "Show emoticons as pictures"
                        checked: window.store.prefs.showEmoticons
                        onToggled: on => window.store.prefs.showEmoticons = on
                    }
                    Check {
                        x: 20
                        text: "Animate them"
                        active: window.store.prefs.showEmoticons
                        checked: window.store.prefs.animateEmoticons
                        onToggled: on => window.store.prefs.animateEmoticons = on
                    }
                    Check {
                        text: "Show server members' names in their role colours"
                        checked: window.store.prefs.roleColors
                        onToggled: on => window.store.prefs.roleColors = on
                    }
                    Check {
                        text: "Send a message with Return (Shift-Return starts a new line)"
                        checked: window.store.prefs.sendWithEnter
                        onToggled: on => window.store.prefs.sendWithEnter = on
                    }
                    Check {
                        text: "Play sounds related to messages"
                        checked: window.store.prefs.soundMessages
                        onToggled: on => window.store.prefs.soundMessages = on
                    }
                }
            }
        }

        // Audio/Video: the microphone and speakers, their levels, Discord's voice processing
        Item {
            anchors.fill: parent
            visible: window.pane === "av"
            onVisibleChanged: if (visible) core.send({ cmd: "audio", refresh: true })
            readonly property var audio: window.store.audio
            Box {
                Column {
                    x: 20; y: 20
                    spacing: 10
                    Row {
                        spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Microphone:" }
                        PopUp {
                            implicitWidth: 260
                            readonly property var choices: [["", "System default"]].concat(window.store.audio?.inputs ?? [])
                            model: choices.map(c => c[1])
                            currentIndex: Math.max(0, choices.findIndex(c => c[0] === window.store.prefs.audioInput))
                            onActivated: index => { window.store.prefs.audioInput = choices[index][0]; window.store.applyAudio() }
                        }
                    }
                    Row {
                        spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Microphone level:" }
                        Slider {
                            width: 260
                            from: 0; to: 200; stepSize: 5
                            value: window.store.prefs.inputPercent
                            onMoved: { window.store.prefs.inputPercent = value; window.store.applyAudio() }
                        }
                    }
                    Row {
                        spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Speakers:" }
                        PopUp {
                            implicitWidth: 260
                            readonly property var choices: [["", "System default"]].concat(window.store.audio?.outputs ?? [])
                            model: choices.map(c => c[1])
                            currentIndex: Math.max(0, choices.findIndex(c => c[0] === window.store.prefs.audioOutput))
                            onActivated: index => { window.store.prefs.audioOutput = choices[index][0]; window.store.applyAudio() }
                        }
                    }
                    Row {
                        spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Speaker volume:" }
                        Slider {
                            width: 260
                            from: 0; to: 200; stepSize: 5
                            value: window.store.prefs.outputPercent
                            onMoved: { window.store.prefs.outputPercent = value; window.store.applyAudio() }
                        }
                    }
                    Row {
                        spacing: 10
                        Label { anchors.verticalCenter: parent.verticalCenter; text: "Voice processing:" }
                        PopUp {
                            implicitWidth: 260
                            model: ["Voice isolation", "Studio"]
                            currentIndex: window.store.prefs.voiceProfile === "Studio" ? 1 : 0
                            onActivated: index => { window.store.prefs.voiceProfile = index === 1 ? "Studio" : "VoiceIsolation"; window.store.applyAudio() }
                        }
                    }
                    Note {
                        x: 160; width: 300
                        text: window.store.audio?.status || "Changes apply to the call you're in at once."
                    }
                }
            }
        }

        // Advanced
        Item {
            anchors.fill: parent
            visible: window.pane === "advanced"
            Box {
                Column {
                    x: 40; y: 22
                    spacing: 10
                    Note { width: 440; text: (window.store.appName + " here talks to Discord through a core built on Serein's client. What it says is written to its log, never what you type or your password.") }
                    PillButtonLink { text: "Show the Core's Log"; onClicked: Qt.openUrlExternally("file://" + core.logPath()) }
                    Item { width: 1; height: 6 }
                    Check {
                        text: "Play sounds related to contact availability"
                        checked: window.store.prefs.soundAvailability
                        onToggled: on => window.store.prefs.soundAvailability = on
                    }
                }
            }
        }

        // About Skype
        Item {
            anchors.fill: parent
            visible: window.pane === "about"
            Column {
                anchors.centerIn: parent
                spacing: 8
                Image { anchors.horizontalCenter: parent.horizontalCenter; source: "file://" + window.store.appIcon; width: 96; height: 96 }
                Text { anchors.horizontalCenter: parent.horizontalCenter; text: window.store.appName; font.family: window.uiFont; font.pixelSize: 16; font.bold: true }
                Note { anchors.horizontalCenter: parent.horizontalCenter; text: "Skype 6.1's look, for Discord. Not made by Microsoft or Discord." }
            }
        }
    }
}
