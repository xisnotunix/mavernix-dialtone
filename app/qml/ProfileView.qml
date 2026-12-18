// A profile (reference/16): Back at the top; the picture large on the left; on the right the
// name, the username, and under lines Mood and the status. Your own lets you write your mood
// and choose your status; someone else's has Send Message and Call.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: profile

    required property var store
    readonly property string user: store.profileUser
    readonly property bool mine: !!store.me && user === store.me.id
    readonly property var person: mine ? store.me : store.person(user)
    readonly property var friend: store.friends.find(f => f.id === user) ?? null
    // what Discord says of them (bio, pronouns, roles where they were met, what's shared)
    readonly property var info: store.profileData
    readonly property var server: store.serverChannels[store.openChannel]?.server ?? null
    readonly property var roles: (info?.roles ?? []).map(id => (server?.roles ?? []).find(r => r[0] === id)).filter(r => !!r)
    readonly property var direct: store.conversations.find(c => c.kind === "direct" && c.recipients[0]?.id === user) ?? null
    property string backTo: "contacts"
    color: "white"
    readonly property string uiFont: Theme.ui

    Connections {
        target: profile.store
        function onPageChanged() { if (profile.store.page !== "profile") profile.backTo = profile.store.page }
    }
    // yours: Discord's profile loaded to edit
    readonly property var own: store.ownProfile
    onMineChanged: if (mine && visible) loadOwn()
    onVisibleChanged: if (mine && visible) loadOwn()
    function loadOwn() {
        store.ownProfileProblem = ""
        core.send({ cmd: "own_profile" })
    }
    // a new picture (chosen in the Finder) or none, until Save
    property string newPicture: ""
    property bool removePicture: false
    property bool choosing: false
    Connections {
        target: core
        function onFilesChosen(paths) {
            if (!profile.choosing) return
            profile.choosing = false
            if (paths.length && paths[0] !== "!portal") { profile.newPicture = paths[0]; profile.removePicture = false }
        }
    }
    function save() {
        const changes = { cmd: "save_profile" }
        if (nameField.text !== (own?.name ?? "")) changes.name = nameField.text
        if (bioField.text !== (own?.bio ?? "")) changes.bio = bioField.text
        if (pronounsField.text !== (own?.pronouns ?? "")) changes.pronouns = pronounsField.text
        if (newPicture !== "") changes.avatar = newPicture
        if (removePicture) changes.remove_avatar = true
        store.ownProfileProblem = ""
        core.send(changes)
        newPicture = ""
        removePicture = false
    }

    // the bar with Back
    Rectangle {
        id: bar
        width: parent.width; height: 44
        gradient: Gradient {
            GradientStop { position: 0; color: "#f7f7f7" }
            GradientStop { position: 1; color: "#ececec" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#d0d0d0" }
        PillButton {
            x: 12; anchors.verticalCenter: parent.verticalCenter
            store: profile.store
            label: "Back"
            onClicked: profile.store.page = profile.backTo === "profile" ? "contacts" : profile.backTo
        }
    }

    Flickable {
        y: bar.height
        width: parent.width; height: parent.height - y
        contentHeight: body.height + 40
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        Item {
            id: body
            width: parent.width
            height: Math.max(picture.y + picture.height + 60, details.y + details.height)

            Rectangle {
                id: picture
                x: 20; y: 20
                width: 194; height: 194
                border.color: "#c8c8c8"
                Image {
                    anchors.fill: parent; anchors.margins: 1
                    fillMode: Image.PreserveAspectCrop
                    source: profile.mine && profile.newPicture !== "" ? "file://" + profile.newPicture
                        : profile.mine && profile.removePicture ? profile.store.image("PictureContact160")
                        : profile.person?.avatar ? profile.person.avatar.replace("size=128", "size=512") : profile.store.image("PictureContact160")
                }
            }
            // Change Picture (the Finder) and Remove, as Skype's profile had under the picture
            Column {
                visible: profile.mine
                x: picture.x; y: picture.y + picture.height + 6
                spacing: 3
                Text {
                    text: "Change Picture"
                    font.family: profile.uiFont; font.pixelSize: 11; color: "#2a6fc9"
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { profile.choosing = true; core.chooseFiles("Choose a Picture") } }
                }
                Text {
                    visible: !!profile.store.me?.avatar || profile.newPicture !== ""
                    text: "Remove Picture"
                    font.family: profile.uiFont; font.pixelSize: 11; color: "#2a6fc9"
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { profile.newPicture = ""; profile.removePicture = true } }
                }
                Text {
                    visible: profile.newPicture !== "" || profile.removePicture
                    text: "Save to change it in Discord"
                    font.family: profile.uiFont; font.pixelSize: 10; color: "#8a8a8a"
                }
            }

            Column {
                id: details
                x: picture.x + picture.width + 36
                y: 24
                width: body.width - x - 24
                spacing: 0

                Text {
                    text: profile.person?.name ?? ""
                    font.family: profile.uiFont; font.pixelSize: 20; font.bold: true
                    color: "#1e1e1e"
                    width: parent.width; elide: Text.ElideRight
                }
                Text {
                    text: (profile.info?.username || profile.person?.username || "") + (profile.info?.pronouns ? "  ·  " + profile.info.pronouns : "")
                    font.family: profile.uiFont; font.pixelSize: 12
                    color: "#7d7d7d"
                }
                Item { width: 1; height: 16 }
                Rectangle { width: parent.width; height: 1; color: "#dcdcdc" }

                // Mood: yours to write, someone else's to read
                Item {
                    width: parent.width; height: 44
                    Text {
                        anchors.right: parent.left; anchors.rightMargin: -90
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Mood"
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a"
                    }
                    Text {
                        visible: !profile.mine
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x
                        elide: Text.ElideRight
                        text: profile.store.moods[profile.user] || "—"
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                    }
                    Rectangle {
                        visible: profile.mine
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(320, parent.width - x); height: 24
                        border.color: moodField.activeFocus ? "#7aa2d6" : "#c3c3c3"
                        TextInput {
                            id: moodField
                            anchors.fill: parent; anchors.leftMargin: 6; anchors.rightMargin: 6
                            verticalAlignment: TextInput.AlignVCenter
                            clip: true
                            text: profile.store.myMood
                            font.family: profile.uiFont; font.pixelSize: 12
                            onEditingFinished: if (text !== profile.store.myMood) profile.store.setMood(text)
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: "#dcdcdc" }

                // Status
                Item {
                    width: parent.width; height: 40
                    Text {
                        x: 40; anchors.verticalCenter: parent.verticalCenter
                        text: "Status"
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a"
                    }
                    Row {
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        spacing: 6
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            source: profile.store.presenceImage(profile.mine
                                ? (profile.store.myStatus === "invisible" ? "offline" : profile.store.myStatus)
                                : profile.store.presenceOf(profile.user))
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: profile.store.statusTitle(profile.mine ? profile.store.myStatus : profile.store.presenceOf(profile.user))
                            font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                        }
                    }
                }
                Rectangle { width: parent.width; height: 1; color: "#dcdcdc"; visible: !!profile.friend?.note }
                Item {
                    visible: !!profile.friend?.note
                    width: parent.width; height: visible ? 40 : 0
                    Text { x: 46; anchors.verticalCenter: parent.verticalCenter; text: "Note"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                    Text {
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x; elide: Text.ElideRight
                        text: profile.friend?.note ?? ""
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                    }
                }
                // yours: the name others see, about you, your pronouns
                Column {
                    visible: profile.mine
                    width: parent.width
                    spacing: 8
                    topPadding: 10
                    bottomPadding: 10
                    component Field: Rectangle {
                        property alias text: input.text
                        property alias input: input
                        property bool multiline: false
                        x: 110
                        width: Math.min(320, parent.width - x)
                        height: multiline ? 64 : 24
                        border.color: input.activeFocus ? "#7aa2d6" : "#c3c3c3"
                        clip: true
                        TextEdit {
                            id: input
                            anchors.fill: parent; anchors.margins: 5
                            wrapMode: parent.multiline ? TextEdit.Wrap : TextEdit.NoWrap
                            font.family: profile.uiFont; font.pixelSize: 12
                            Keys.onReturnPressed: event => { if (!parent.multiline) profile.save(); else event.accepted = false }
                        }
                    }
                    Item {
                        width: parent.width; height: 24
                        Text { anchors.right: parent.left; anchors.rightMargin: -100; anchors.verticalCenter: parent.verticalCenter
                               text: "Name"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                        Field { id: nameField; text: profile.own?.name ?? profile.store.me?.name ?? "" }
                    }
                    Item {
                        width: parent.width; height: 64
                        Text { anchors.right: parent.left; anchors.rightMargin: -100; y: 4
                               text: "About"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                        Field { id: bioField; multiline: true; text: profile.own?.bio ?? "" }
                    }
                    Item {
                        width: parent.width; height: 24
                        Text { anchors.right: parent.left; anchors.rightMargin: -100; anchors.verticalCenter: parent.verticalCenter
                               text: "Pronouns"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                        Field { id: pronounsField; text: profile.own?.pronouns ?? "" }
                    }
                    Row {
                        x: 110
                        spacing: 10
                        PillButton {
                            store: profile.store
                            label: profile.own?.saving ? "Saving…" : "Save"
                            active: !!profile.own?.loaded && !profile.own?.saving && !profile.own?.loading
                            onClicked: profile.save()
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 260; elide: Text.ElideRight
                            text: profile.store.ownProfileProblem || (profile.own?.loading ? "Loading your profile…" : "")
                            font.family: profile.uiFont; font.pixelSize: 11
                            color: profile.store.ownProfileProblem ? "#c0392b" : "#8a8a8a"
                        }
                    }
                }

                // About me (Discord's bio)
                Item {
                    visible: !profile.mine && !!profile.info?.bio
                    width: parent.width; height: visible ? bio.implicitHeight + 20 : 0
                    Text { x: 46; y: 10; text: "About"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                    Text {
                        id: bio
                        x: 110; y: 10; width: parent.width - x
                        wrapMode: Text.Wrap
                        text: profile.info?.bio ?? ""
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                    }
                }
                // their roles on this server, in their colours
                Item {
                    visible: profile.roles.length > 0
                    width: parent.width; height: visible ? roleFlow.height + 20 : 0
                    Text { x: 46; y: 12; text: "Roles"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                    Flow {
                        id: roleFlow
                        x: 110; y: 10; width: parent.width - x
                        spacing: 5
                        Repeater {
                            model: profile.roles
                            Rectangle {
                                required property var modelData
                                width: roleName.implicitWidth + 18; height: 18; radius: 9
                                color: "#f1f1f1"; border.color: "#d3d3d3"
                                Rectangle { x: 6; anchors.verticalCenter: parent.verticalCenter; width: 7; height: 7; radius: 4; color: modelData[1] }
                                Text { id: roleName; x: 15; anchors.verticalCenter: parent.verticalCenter
                                       text: modelData[2] ?? "role"
                                       font.family: profile.uiFont; font.pixelSize: 11; color: "#333" }
                            }
                        }
                    }
                }
                // in common
                Item {
                    visible: !profile.mine && ((profile.info?.mutual_servers ?? []).length + (profile.info?.mutual_friends ?? []).length) > 0
                    width: parent.width; height: visible ? 36 : 0
                    Text { x: 22; anchors.verticalCenter: parent.verticalCenter; text: "In common"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                    Text {
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x; elide: Text.ElideRight
                        text: {
                            const names = (profile.info?.mutual_servers ?? []).map(id => profile.store.servers.find(s => s.id === id)?.name).filter(n => !!n)
                            const friends = (profile.info?.mutual_friends ?? []).length
                            return names.join(", ") + (friends ? (names.length ? " · " : "") + friends + (friends === 1 ? " friend" : " friends") : "")
                        }
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                    }
                }
                // connected accounts
                Item {
                    visible: (profile.info?.connections ?? []).length > 0
                    width: parent.width; height: visible ? 36 : 0
                    Text { x: 24; anchors.verticalCenter: parent.verticalCenter; text: "Accounts"; font.family: profile.uiFont; font.pixelSize: 12; color: "#8a8a8a" }
                    Text {
                        x: 110; anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x; elide: Text.ElideRight
                        text: (profile.info?.connections ?? []).map(c => c.kind + ": " + c.name + (c.verified ? " ✓" : "")).join("   ")
                        font.family: profile.uiFont; font.pixelSize: 12; color: "#222"
                    }
                }
                Rectangle { width: parent.width; height: 1; color: "#dcdcdc" }
                Item { width: 1; height: 18 }

                // someone else: write to them, call them
                Row {
                    visible: !profile.mine
                    x: 110
                    spacing: 8
                    PillButton {
                        store: profile.store
                        label: "Send Message"
                        active: !!profile.direct
                        onClicked: profile.store.open(profile.direct.id)
                    }
                    PillButton {
                        visible: !profile.friend && !!profile.info?.username
                        store: profile.store
                        label: "Add Contact"
                        onClicked: profile.store.addFriend(profile.info.username)
                    }
                    PillButton {
                        store: profile.store
                        label: "Call"
                        active: !!profile.direct && !profile.store.activeCall
                        onClicked: { profile.store.open(profile.direct.id); profile.store.startCall(profile.direct.id) }
                    }
                }
                Row {
                    visible: profile.mine
                    x: 110
                    spacing: 8
                    PillButton { store: profile.store; label: "Preferences…"; onClicked: profile.store.showPreferences("general") }
                    PillButton { store: profile.store; label: "Sign Out"; onClicked: profile.store.signOut() }
                }
            }
        }
    }
}
