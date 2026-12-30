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
            GradientStop { position: 0; color: toolbar.active ? "#dadada" : "#eeeeee" }
            GradientStop { position: 1; color: toolbar.active ? "#b1b1b1" : "#e0e0e0" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: toolbar.active ? "#696969" : "#a0a0a0" }
        Row {
            x: 4
            height: parent.height
            Repeater {
                model: window.panes
                // the chosen one: shaded in the middle and fading up and down, between two dark lines
                // (reference/vm/06-prefs-5b)
                Item {
                    id: paneButton
                    required property var modelData
                    readonly property bool chosen: window.pane === modelData.id
                    width: Math.max(32, label.implicitWidth) + 11
                    height: toolbar.height - 1
                    component Edge: Rectangle {
                        property real strength: 1
                        visible: paneButton.chosen
                        width: 1; height: parent.height
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.5; color: Qt.rgba(0, 0, 0, 0.46 * strength) }
                            GradientStop { position: 1; color: Qt.rgba(0, 0, 0, 0.05 * strength) }
                        }
                    }
                    Rectangle {
                        visible: paneButton.chosen
                        anchors.fill: parent
                        gradient: Gradient {
                            GradientStop { position: 0; color: "transparent" }
                            GradientStop { position: 0.3; color: "#1b000000" }
                            GradientStop { position: 0.75; color: "#1b000000" }
                            GradientStop { position: 1; color: "#04000000" }
                        }
                    }
                    Edge {}
                    Edge { x: 1; strength: 0.25 }
                    Edge { x: parent.width - 1; strength: 0.25 }
                    Edge { x: parent.width }
                    Image {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 6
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
                        style: Text.Raised; styleColor: "#60ffffff"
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

    // a Mac check box: a small rounded square, blue with a check when on, or with a dash when
    // only some of what it stands for is on (a click then turns all of it on)
    component Check: Item {
        id: check
        property string text
        property bool checked: false
        property int checkState: checked ? Qt.Checked : Qt.Unchecked
        property bool active: true
        signal toggled(bool on)
        implicitWidth: line.implicitWidth
        implicitHeight: 18
        opacity: active ? 1 : 0.45
        Row {
            id: line
            spacing: 5
            anchors.verticalCenter: parent.verticalCenter
            Rectangle {
                id: box
                width: 14; height: 14
                radius: 3
                anchors.verticalCenter: parent.verticalCenter
                readonly property bool blue: check.checkState !== Qt.Unchecked
                border.color: blue ? "#56569c" : "#8a8a8a"
                gradient: Gradient {
                    GradientStop { position: 0; color: box.blue ? "#d8ebff" : "#ffffff" }
                    GradientStop { position: 0.5; color: box.blue ? "#90c8fb" : "#f3f3f3" }
                    GradientStop { position: 1; color: box.blue ? "#c4effd" : "#e6e6e6" }
                }
                Rectangle { anchors.centerIn: parent; visible: check.checkState === Qt.PartiallyChecked; width: 8; height: 2; color: "#011832" }
                // (the check reaches out of the square, as the Mac's does)
                Text { anchors.centerIn: parent; anchors.horizontalCenterOffset: 1; anchors.verticalCenterOffset: -2; visible: check.checkState === Qt.Checked; text: "✓"; font.pixelSize: 16; font.bold: true; color: "#011832" }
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
            onClicked: check.toggled(check.checkState !== Qt.Checked)
        }
    }

    // an action written as a blue link, as Skype's preferences had them
    component PillButtonLink: Text {
        signal clicked()
        font.family: window.uiFont; font.pixelSize: 12
        color: "#2a6fc9"
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }

    // a pop-up menu's two small triangles
    component Arrows: Canvas {
        width: 5; height: 12
        onPaint: {
            const c = getContext("2d")
            c.fillStyle = "#4a4a4a"
            c.beginPath(); c.moveTo(0, 4.5); c.lineTo(2.5, 0.5); c.lineTo(5, 4.5); c.closePath(); c.fill()
            c.beginPath(); c.moveTo(0, 7.5); c.lineTo(2.5, 11.5); c.lineTo(5, 7.5); c.closePath(); c.fill()
        }
    }

    // a pop-up menu, as a Mac one: white, rounded, the arrows on the right
    component PopUp: ComboBox {
        id: combo
        implicitWidth: 190
        implicitHeight: 22
        font.family: window.uiFont
        font.pixelSize: 13
        // (Qt's own text field cut the letters' tails off)
        contentItem: Text {
            leftPadding: 8; topPadding: -6; bottomPadding: -6
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            text: combo.displayText
            font: combo.font
            opacity: combo.enabled ? 1 : 0.5
        }
        background: Rectangle {
            radius: 4
            border.color: "#9a9a9a"
            gradient: Gradient {
                GradientStop { position: 0; color: "#ffffff" }
                GradientStop { position: 1; color: "#ececec" }
            }
        }
        indicator: Arrows { x: combo.width - width - 6; anchors.verticalCenter: parent.verticalCenter }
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
                y: 20
                z: 2
                Repeater {
                    model: [{ id: "overview", title: "Overview" }, { id: "details", title: "Details" }]
                    // two halves of one white button, the chosen one pressed in (dark grey)
                    Rectangle {
                        id: half
                        required property var modelData
                        required property int index
                        readonly property bool chosen: window.tab === modelData.id
                        width: tabLabel.implicitWidth + 24
                        height: 21
                        topLeftRadius: index === 0 ? 4 : 0; bottomLeftRadius: topLeftRadius
                        topRightRadius: index === 1 ? 4 : 0; bottomRightRadius: topRightRadius
                        color: chosen ? "#646464" : "#949494"
                        Rectangle {
                            x: half.index === 0 ? 1 : 0; y: 1
                            width: parent.width - 1; height: parent.height - 2
                            topLeftRadius: half.index === 0 ? 3 : 0; bottomLeftRadius: topLeftRadius
                            topRightRadius: half.index === 1 ? 3 : 0; bottomRightRadius: topRightRadius
                            gradient: Gradient {
                                GradientStop { position: 0; color: half.chosen ? "#707070" : "#ffffff" }
                                GradientStop { position: 0.2; color: half.chosen ? "#8c8c8c" : "#ffffff" }
                                GradientStop { position: 0.52; color: half.chosen ? "#949494" : "#f3f3f3" }
                                GradientStop { position: 0.55; color: half.chosen ? "#959595" : "#ececec" }
                                GradientStop { position: 1; color: half.chosen ? "#a4a4a4" : "#f2f2f2" }
                            }
                        }
                        Text {
                            id: tabLabel
                            anchors.centerIn: parent
                            text: modelData.title
                            font.family: window.uiFont; font.pixelSize: 13
                            color: parent.chosen ? "white" : "black"
                        }
                        MouseArea { anchors.fill: parent; onClicked: window.tab = modelData.id }
                    }
                }
            }
            Rectangle {
                x: 20; y: 30
                width: parent.width - 40
                height: parent.height - y - 18
                radius: 5
                color: "#e3e3e3"
                border.color: "#c2c2c2"

                // Overview, measured on reference/vm/06-prefs-5 (the last line on reference/28)
                Item {
                    visible: window.tab === "overview"
                    Check {
                        x: 140; y: 18
                        text: "Display visual notifications"
                        checked: window.store.prefs.notifyVisual
                        onToggled: on => window.store.prefs.notifyVisual = on
                    }
                    Label { x: 140; y: 44; width: 73; horizontalAlignment: Text.AlignRight; text: "Using:" }
                    PopUp {
                        x: 220; y: 41; width: 200
                        font.pixelSize: 13
                        enabled: window.store.prefs.notifyVisual
                        model: ["Built-in notifications", "Notification Center"]
                        currentIndex: window.store.prefs.notifyUsing === "center" ? 1 : 0
                        onActivated: index => window.store.prefs.notifyUsing = index === 1 ? "center" : "builtin"
                    }
                    Label { x: 140; y: 70; width: 73; horizontalAlignment: Text.AlignRight; text: "Position:" }
                    PopUp {
                        readonly property var corners: ["topLeft", "topRight", "bottomLeft", "bottomRight"]
                        x: 220; y: 67; width: 200
                        font.pixelSize: 13
                        enabled: window.store.prefs.notifyVisual && window.store.prefs.notifyUsing !== "center"
                        model: ["Top Left", "Top Right", "Bottom Left", "Bottom Right"]
                        currentIndex: Math.max(0, corners.indexOf(window.store.prefs.notifyPosition))
                        onActivated: index => window.store.prefs.notifyPosition = corners[index]
                    }
                    Check {
                        x: 140; y: 106
                        text: "Play sounds related to calls"
                        checkState: window.store.soundsOf("soundCalls")
                        onToggled: on => window.store.setSounds("soundCalls", on)
                    }
                    Check {
                        x: 140; y: 132
                        text: "Play sounds related to messages"
                        checkState: window.store.soundsOf("soundMessages")
                        onToggled: on => window.store.setSounds("soundMessages", on)
                    }
                    Check {
                        x: 140; y: 158
                        text: "Play sounds related to contact availability"
                        checkState: window.store.soundsOf("soundAvailability")
                        onToggled: on => window.store.setSounds("soundAvailability", on)
                    }
                    Check {
                        x: 140; y: 184
                        text: "Stop notifications while recording or sharing screens"
                        checked: window.store.prefs.stopWhileSharing
                        onToggled: on => window.store.prefs.stopWhileSharing = on
                    }
                }
                // Details (AlertsPreferencesView.nib, reference/vm/06-prefs-5b): what one event does
                Item {
                    id: details
                    visible: window.tab === "details"
                    anchors { fill: parent; leftMargin: 12; topMargin: -2 }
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
                            GradientStop { position: 0.3; color: "#fdfdfd" }
                            GradientStop { position: 0.52; color: "#f3f3f3" }
                            GradientStop { position: 0.55; color: "#ececec" }
                            GradientStop { position: 1; color: "#f2f2f2" }
                        }
                        Image { visible: pop.icon !== ""; x: 7; anchors.verticalCenter: parent.verticalCenter; source: pop.icon }
                        Text {
                            x: pop.icon !== "" ? 24 : 8; anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - x - 20; elide: Text.ElideRight
                            text: pop.label
                            font.family: window.uiFont; font.pixelSize: 13
                        }
                        Arrows { x: parent.width - width - 6; anchors.verticalCenter: parent.verticalCenter }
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
                        checkState: window.store.soundsOf("soundCalls")
                        onToggled: on => window.store.setSounds("soundCalls", on)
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
                        checkState: window.store.soundsOf("soundMessages")
                        onToggled: on => window.store.setSounds("soundMessages", on)
                    }
                }
            }
        }

        // Audio/Video (AVPreferencesView.nib, reference/vm/nibs): the microphone with its level, the
        // speakers with their volume, the camera. Ringing ("Ring on All Devices") is left out: the
        // window's sounds play where the system plays them. What the core doesn't report isn't shown.
        Item {
            id: av
            anchors.fill: parent
            visible: window.pane === "av"
            readonly property var audio: window.store.audio
            readonly property var prefs: window.store.prefs
            readonly property bool showing: visible && window.visible && window.visibility !== Window.Minimized
            onShowingChanged: if (showing) core.send({ cmd: "audio", refresh: true })
            // the microphone is listened to only while this pane shows
            readonly property bool metering: showing && !!audio?.meter
            onMeteringChanged: { core.send({ cmd: "audio", meter: metering }); if (!metering) window.store.micLevel = null }
            // Skype's switch; off is Discord's "Studio": the sound as the microphone gives it
            readonly property bool automatic: prefs.voiceProfile !== "Studio"

            readonly property int checkY: audio?.meter ? 73 : 50
            readonly property int speakersY: checkY + 33 + (micSlider.visible ? 28 : 0)
            readonly property int lineY: speakersY + 66

            // a menu of devices, the system's own first
            component Devices: Pop {
                id: devices
                property var list: []
                property string chosen
                signal picked(string id)
                readonly property var choices: [["", "System default"]].concat(list)
                x: 203; width: 278
                label: (choices.find(c => c[0] === chosen) ?? choices[0])[1]
                FontMetrics { id: letters; font.family: window.uiFont; font.pixelSize: 13 }
                onPressed: {
                    picker.width = Math.min(window.width - 40, Math.max(width, 48 + Math.max(...choices.map(c => letters.advanceWidth(c[1])))))
                    picker.entries = choices.map(c => ({ text: letters.elidedText(c[1], Text.ElideRight, picker.width - 40),
                        checked: c[0] === chosen, action: () => { picked(c[0]); window.store.applyAudio() } }))
                    picker.popupAt(devices, -13, -4)
                }
            }

            Label { x: 46; y: 22; text: "Microphone:" }
            Devices {
                y: 20
                list: av.audio?.inputs ?? []
                chosen: av.prefs.audioInput
                onPicked: id => av.prefs.audioInput = id
            }
            // the level, in Skype's blue cells: -60 dB and below is silence
            Row {
                id: meter
                visible: !!av.audio?.meter
                x: 206; y: 50
                spacing: 8
                readonly property int lit: window.store.micLevel === null ? 0
                    : Math.max(0, Math.min(18, Math.round((window.store.micLevel + 60) / 60 * 18)))
                Repeater {
                    model: 18
                    Image { required property int index; source: window.store.image(index < meter.lit ? "AVSoundTestOn" : "AVSoundTestOff") }
                }
            }
            Check {
                x: 204; y: av.checkY - 2
                text: "Automatically adjust microphone settings"
                checked: av.automatic
                onToggled: on => { av.prefs.voiceProfile = on ? "VoiceIsolation" : "Studio"; window.store.applyAudio() }
            }
            // by hand: how loud the microphone is
            Label { visible: micSlider.visible; x: 46; y: micSlider.y; text: "Microphone level:" }
            MacSlider {
                id: micSlider
                visible: !av.automatic || av.prefs.inputPercent !== 100 || pressed
                x: 204; y: av.checkY + 25; width: 276
                from: 0; to: 200; stepSize: 5
                value: av.prefs.inputPercent
                onMoved: { av.prefs.inputPercent = value; window.store.applyAudio() }
            }
            Label { x: 46; y: av.speakersY + 2; text: "Speakers:" }
            Devices {
                y: av.speakersY
                list: av.audio?.outputs ?? []
                chosen: av.prefs.audioOutput
                onPicked: id => av.prefs.audioOutput = id
            }
            Label { x: 46; y: av.speakersY + 30; text: "Volume:" }
            MacSlider {
                x: 204; y: av.speakersY + 29; width: 276
                from: 0; to: 200; stepSize: 5
                value: av.prefs.outputPercent
                onMoved: { av.prefs.outputPercent = value; window.store.applyAudio() }
            }
            Rectangle { x: 20; y: av.lineY; width: parent.width - 40; height: 1; color: "#898989" }
            Label { visible: camera.visible; x: 46; y: camera.y + 2; text: "Camera:" }
            Devices {
                id: camera
                visible: !!av.audio?.cameras
                enabled: list.length > 0
                y: av.lineY + 17
                list: av.audio?.cameras ?? []
                chosen: av.prefs.cameraDevice
                onPicked: id => av.prefs.cameraDevice = id
                label: list.length ? (choices.find(c => c[0] === chosen) ?? choices[0])[1] : "No Camera"
            }
            // what is wrong with the devices, when something is
            Note {
                x: 204; y: av.lineY + (camera.visible ? 50 : 14); width: 276
                text: ["Audio devices loaded", "Looking for audio devices…"].includes(av.audio?.status) ? "" : av.audio?.status ?? ""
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
                        checkState: window.store.soundsOf("soundAvailability")
                        onToggled: on => window.store.setSounds("soundAvailability", on)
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
