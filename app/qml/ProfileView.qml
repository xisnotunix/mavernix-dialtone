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

    // ProfileContainerView.nib as the real 6.1 drew it (reference/vm/nibs/ProfileContainerView.png):
    // the picture 220 at 20, the lines from 269 to 20 before the edge, the small bold names of
    // things ending at 377 and what they are at 391
    readonly property color linkColor: "#007ec4"
    // DashedLineBox: two on, one off
    component Dashes: Item {
        height: 1; clip: true
        Row { spacing: 1; Repeater { model: Math.ceil(parent.parent.width / 3); Rectangle { width: 2; height: 1; color: "#d5d5d5" } } }
    }
    component Caption: Text {
        width: 108; y: 10
        horizontalAlignment: Text.AlignRight
        font.family: profile.uiFont; font.pixelSize: 11; font.bold: true
        color: "#4d000000"
    }
    component Value: Text {
        x: 122; y: 10
        width: parent.width - x; elide: Text.ElideRight
        textFormat: Text.PlainText
        font.family: profile.uiFont; font.pixelSize: 11
        color: "black"
    }

    // the bar with Back
    Rectangle {
        id: bar
        width: parent.width; height: 49
        gradient: Gradient {
            GradientStop { position: 0; color: "#f8f8f8" }
            GradientStop { position: 1; color: "#f0f0f0" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#cccccc" }
        PillButton {
            x: 13; anchors.verticalCenter: parent.verticalCenter
            store: profile.store
            label: "Back"
            onClicked: profile.store.page = profile.backTo === "profile" ? "contacts" : profile.backTo
        }
    }

    Flickable {
        y: bar.height
        width: parent.width; height: parent.height - y
        contentHeight: body.height + 20
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        Item {
            id: body
            width: parent.width
            height: foot.y + 58

            Rectangle {
                id: picture
                x: 20; y: 20
                width: 220; height: 220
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
                    font.family: profile.uiFont; font.pixelSize: 11; color: profile.linkColor
                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                onClicked: { profile.choosing = true; core.chooseFiles("Choose a Picture") } }
                }
                Text {
                    visible: !!profile.store.me?.avatar || profile.newPicture !== ""
                    text: "Remove Picture"
                    font.family: profile.uiFont; font.pixelSize: 11; color: profile.linkColor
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
                x: 269
                width: body.width - x - 20

                Item {
                    width: parent.width; height: 87
                    Text {
                        x: 122; y: 26
                        text: profile.person?.name ?? ""
                        textFormat: Text.PlainText
                        font.family: Theme.helveticaNeue; font.pixelSize: 21; font.bold: true
                        color: "black"
                        width: parent.width - x; elide: Text.ElideRight
                    }
                    Text {
                        x: 122; y: 56
                        width: parent.width - x; elide: Text.ElideRight
                        text: (profile.info?.username || profile.person?.username || "") + (profile.info?.pronouns ? "  ·  " + profile.info.pronouns : "")
                        textFormat: Text.PlainText
                        font.family: profile.uiFont; font.pixelSize: 13
                        color: "#80000000"
                    }
                }
                Dashes { width: parent.width }

                // Mood: yours to write, someone else's to read
                Item {
                    width: parent.width; height: 50
                    Caption { y: 18; text: "Mood" }
                    Value { visible: !profile.mine; y: 18; text: profile.store.moods[profile.user] || "—" }
                    Rectangle {
                        visible: profile.mine
                        x: 116; anchors.verticalCenter: parent.verticalCenter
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
                Dashes { width: parent.width }
                Item { width: 1; height: 10 }

                // Status
                Item {
                    width: parent.width; height: 34
                    Caption { y: 8; text: "Status" }
                    Row {
                        x: 120; y: 8
                        spacing: 5
                        Image {
                            anchors.verticalCenter: parent.verticalCenter
                            source: profile.store.presenceImage(profile.mine
                                ? (profile.store.myStatus === "invisible" ? "offline" : profile.store.myStatus)
                                : profile.store.presenceOf(profile.user))
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: profile.store.statusTitle(profile.mine ? profile.store.myStatus : profile.store.presenceOf(profile.user))
                            font.family: profile.uiFont; font.pixelSize: 11; color: "black"
                        }
                    }
                }
                Item {
                    visible: !!profile.friend?.note
                    width: parent.width; height: visible ? 34 : 0
                    Caption { text: "Note" }
                    Value { text: profile.friend?.note ?? "" }
                }
                // yours: the name others see, about you, your pronouns
                Column {
                    visible: profile.mine
                    width: parent.width
                    spacing: 8
                    topPadding: 2
                    bottomPadding: 10
                    component Field: Rectangle {
                        property alias text: input.text
                        property alias input: input
                        property bool multiline: false
                        x: 116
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
                        Caption { y: 5; text: "Name" }
                        Field { id: nameField; text: profile.own?.name ?? profile.store.me?.name ?? "" }
                    }
                    Item {
                        width: parent.width; height: 64
                        Caption { y: 5; text: "About Me" }
                        Field { id: bioField; multiline: true; text: profile.own?.bio ?? "" }
                    }
                    Item {
                        width: parent.width; height: 24
                        Caption { y: 5; text: "Pronouns" }
                        Field { id: pronounsField; text: profile.own?.pronouns ?? "" }
                    }
                    Row {
                        x: 116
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
                    Caption { text: "About Me" }
                    Text {
                        id: bio
                        x: 122; y: 10; width: parent.width - x
                        wrapMode: Text.Wrap
                        text: profile.info?.bio ?? ""
                        font.family: profile.uiFont; font.pixelSize: 11; color: "black"
                    }
                }
                // their roles on this server, in their colours
                Item {
                    visible: profile.roles.length > 0
                    width: parent.width; height: visible ? roleFlow.height + 20 : 0
                    Caption { text: "Roles" }
                    Flow {
                        id: roleFlow
                        x: 122; y: 8; width: parent.width - x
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
                    width: parent.width; height: visible ? 34 : 0
                    Caption { text: "In common" }
                    Value {
                        text: {
                            const names = (profile.info?.mutual_servers ?? []).map(id => profile.store.servers.find(s => s.id === id)?.name).filter(n => !!n)
                            const friends = (profile.info?.mutual_friends ?? []).length
                            return names.join(", ") + (friends ? (names.length ? " · " : "") + friends + (friends === 1 ? " friend" : " friends") : "")
                        }
                    }
                }
                // connected accounts
                Item {
                    visible: (profile.info?.connections ?? []).length > 0
                    width: parent.width; height: visible ? 34 : 0
                    Caption { text: "Accounts" }
                    Value {
                        text: (profile.info?.connections ?? []).map(c => c.kind + ": " + c.name + (c.verified ? " ✓" : "")).join("   ")
                    }
                }
            }
            Dashes { id: foot; x: 20; y: Math.max(291, details.height + 12); width: body.width - 40 }
            Item {
                // (under what is told of them, further left where that doesn't fit)
                x: Math.max(20, Math.min(391, body.width - 20 - childrenRect.width)); y: foot.y + 18

                // someone else: write to them, call them
                Row {
                    visible: !profile.mine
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
                    spacing: 8
                    PillButton { store: profile.store; label: "Preferences…"; onClicked: profile.store.showPreferences("general") }
                    PillButton { store: profile.store; label: "Sign Out"; onClicked: profile.store.signOut() }
                }
            }
        }
    }
}
