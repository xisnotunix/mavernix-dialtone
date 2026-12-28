// A conversation, as Skype 6 showed one (reference/17, 20, 21): the header (picture in a frame,
// two for a group; the star of Favorites; the name; under it presence and mood, or for a group
// "▾ N people", which opens a row of its people as blue pills; on the right the round + and
// the green "Video Call ▾"), the chat (Skype's own chat style), and at the bottom the message
// field with its round button on the left and the emoticon menu inside it on the right.
// A server's channel reads as a group: its server's picture, "#name", the server's name.

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic
import QtQuick.Dialogs

Rectangle {
    id: view

    required property var store
    readonly property var current: store.conversation(store.openChannel)
    readonly property bool group: current?.kind === "group"
    readonly property bool channel: current?.kind === "channel"
    readonly property bool forum: channel && store.isForum(store.openChannel)
    readonly property int posts: forum && store.forum?.channel === store.openChannel ? store.forum.posts.length : 0
    // a server's text channel, where threads can be started
    readonly property bool threaded: channel && !forum && !current.parent && [0, 5].includes(current.channelKind)
    // this conversation's call, shown at the top in place of the header
    readonly property bool inCall: !!store.activeCall && store.activeCall.channel === store.openChannel
    property bool showPeople: false
    // the echo service and a server's channel you can't write in take no files
    readonly property bool canWrite: !!current && !current.echo

    color: "white"
    readonly property string uiFont: Theme.ui

    onCurrentChanged: showPeople = shotWindow === "members"

    // a picture in Skype's thin frame
    component Framed: Rectangle {
        property url source
        property bool framed: true
        color: "white"
        border.color: framed ? "#a9a9a9" : "transparent"
        Image {
            anchors.fill: parent
            anchors.margins: parent.framed ? 1 : 0
            source: parent.source
            fillMode: Image.PreserveAspectCrop
        }
    }

    // --- the header
    CallView {
        id: callPanel
        visible: view.inCall
        compact: true
        store: view.store
        width: parent.width
        height: visible ? Math.min(330, parent.height * 0.55) : 0
    }

    Rectangle {
        id: header
        visible: !view.inCall
        width: parent.width
        // ConversationHeaderView (reference/vm/fake): 76 high, #f2f2f2 to #e6e6e6, a #b4b4b4 line
        // with its people shown: a dotted line under the name, the pills 13 below it (125 in all)
        height: 77 + (people.visible ? people.height + 26 : 0)
        gradient: Gradient {
            GradientStop { position: 0; color: "#f2f2f2" }
            GradientStop { position: 1; color: "#e6e6e6" }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#b4b4b4" }

        // the picture: one, two overlapping for a group, the server's for a channel
        Item {
            id: pictures
            x: 13; y: 13
            width: 50; height: 50
            // a person's picture opens their profile
            MouseArea {
                anchors.fill: parent
                enabled: view.current?.kind === "direct" && !view.current?.echo
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: view.store.showProfile(view.current.recipients[0].id)
            }
            Framed {
                visible: view.group
                x: 0; y: 0; width: 37; height: 37
                source: view.current?.recipients?.[1]?.avatar || view.store.image("PictureContact46")
            }
            // one picture alone has no frame (EnhancedImageView 50 x 50)
            Framed {
                framed: view.group
                x: view.group ? 13 : 0; y: view.group ? 13 : 0
                width: view.group ? 37 : 50; height: width
                source: (view.channel ? view.current.server.icon
                         : view.current?.recipients?.[0]?.avatar) || view.store.image("PictureContact46")
            }
        }

        Image {
            id: star
            x: 75; y: 20
            source: view.store.image(view.store.isFavorite(view.store.openChannel) ? "StarOn" : "StarOff")
            MouseArea { anchors.fill: parent; anchors.margins: -4; onClicked: view.store.toggleFavorite(view.store.openChannel) }
        }
        Text {
            id: name
            // HeaderTitleTextField: Helvetica Bold 15
            x: 99; y: 19
            width: plus.x - x - 12
            elide: Text.ElideRight
            text: view.store.title(view.current)
            font.family: Theme.helvetica; font.pixelSize: 15; font.bold: true
            color: "black"
        }
        // under the name: presence and mood; "▾ N people"; or the server
        Row {
            x: 75; y: 43
            spacing: 10
            Image {
                visible: !view.group && !view.channel
                anchors.verticalCenter: parent.verticalCenter
                source: view.store.presenceImage(view.store.statusOf(view.current))
            }
            Text {
                anchors.verticalCenter: parent.verticalCenter
                text: view.group ? (view.showPeople ? "▼ " : "▶ ") + (view.current.recipients.length + 1) + " people"
                      : view.forum ? view.current.server.name + "      " + (view.posts === 1 ? "1 post" : view.posts + (view.store.forum?.more ? "+" : "") + " posts")
                      : view.channel ? view.current.server.name + (view.current.parent ? "  ›  #" + view.current.parent.name : "") + "   " + (view.showPeople ? "◀ Hide members" : "▶ Members")
                      : view.store.moodOf(view.current)
                font.family: view.uiFont; font.pixelSize: 11
                color: "#6c6c6c"
                MouseArea {
                    anchors.fill: parent
                    enabled: view.group || view.channel && !view.forum
                    cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                    onClicked: view.showPeople = !view.showPeople
                }
            }
        }

        // the round + (add people) and the green Video Call pill with its menu
        Image {
            id: plus
            anchors.right: callPill.visible ? callPill.left : parent.right; anchors.rightMargin: callPill.visible ? 8 : 12
            y: 23
            source: view.store.image(plusArea.pressed || addPeople.visible ? "PlusButtonDown" : "PlusButton")
            visible: !view.forum
            opacity: view.channel && !view.threaded || view.current?.echo ? 0.5 : 1
            MouseArea {
                id: plusArea
                anchors.fill: parent
                enabled: (!view.channel || view.threaded) && !view.current?.echo
                onClicked: if (view.threaded) threadMenu.popupAt(plus, plus.width - threadMenu.width, plus.height + 2); else addPeople.open()
            }
            ToolTip.visible: plusHover.hovered && !addPeople.visible
            ToolTip.text: view.threaded ? "Threads" : "Add people"
            HoverHandler { id: plusHover }
            AddPeoplePopover {
                id: addPeople
                store: view.store
                channel: view.store.openChannel
                x: plus.width / 2 - width + 34
                y: plus.height + 10
            }
        }
        Row {
            id: callPill
            visible: !view.channel || [2, 13].includes(view.current.channelKind)
            anchors.right: parent.right; anchors.rightMargin: 8
            y: 23
            // LargeTitledCallPopUpButton (reference/vm/fake): the phone, the title 14 in, a split,
            // the menu's arrow
            Image { source: view.store.image("LargeCallPillLeft") }
            Image {
                source: view.store.image("LargeCallPillMiddle")
                width: callLabel.implicitWidth + 23
                fillMode: Image.Stretch
                Text {
                    id: callLabel
                    x: 14; y: 8
                    // a voice call for now: video comes later
                    text: view.store.activeCall && view.store.activeCall.channel === view.store.openChannel ? "In Call"
                        : (view.store.rooms[view.store.openChannel] ?? []).length ? "Join Call" : "Call"
                    font.family: view.uiFont; font.pixelSize: 12
                    color: "white"
                    style: Text.Raised; styleColor: "#3d8a1c"
                }
            }
            Image { source: view.store.image("LargeCallPillSplit") }
            Image { id: pillArrow; source: view.store.image("LargeCallPillRightMenu" + (arrowArea.pressed || callMenu.visible ? "Down" : "")) }
        }
        // the pill calls; while this conversation is in a call, it opens the call
        MouseArea {
            anchors.fill: callPill
            visible: callPill.visible
            onClicked: {
                if (view.store.activeCall && view.store.activeCall.channel === view.store.openChannel) view.store.page = "call"
                else view.store.startCall(view.store.openChannel)
            }
        }
        // its arrow: a video call, or a voice one (reference/20: 111 wide, right under the pill)
        MouseArea {
            id: arrowArea
            anchors.right: callPill.right
            y: callPill.y
            width: pillArrow.width + 2; height: callPill.height
            visible: callPill.visible
            enabled: !view.store.activeCall
            onClicked: callMenu.popupAt(callPill, callPill.width - callMenu.width, callPill.height)
        }
        MacMenu {
            id: callMenu
            parent: view
            width: 111
            entries: [
                { text: "Video Call", enabled: !view.current?.echo && !view.current?.sms, action: () => view.store.startVideoCall(view.store.openChannel) },
                { text: "Call", action: () => view.store.startCall(view.store.openChannel) }
            ]
        }
        PillButton {
            visible: view.forum
            anchors.right: parent.right; anchors.rightMargin: 12
            y: 27
            store: view.store
            label: "New Post"
            active: view.store.forum?.can_post === true
            onClicked: forumPage.item.writePost()
        }
        // the round + of a channel: its threads, and a new one
        MacMenu {
            id: threadMenu
            parent: view
            width: 230
            entries: [{ text: "New Thread…", action: () => view.askThread(null) }].concat((view.store.threads[view.store.openChannel] ?? []).length ? ["-"] : [],
                (view.store.threads[view.store.openChannel] ?? []).slice(0, 15).map(t => ({ text: t.name, action: () => view.store.open(t.id) })))
        }
        MacMenu {
            id: personMenu
            parent: view
            width: 180
        }

        Row {
            visible: people.visible
            x: 13; y: 76
            Repeater {
                model: people.visible ? Math.ceil((header.width - 27) / 2) : 0
                Item { width: 2; height: 1; Rectangle { width: 1; height: 1; color: "#b0b0b0" } }
            }
        }
        // the people of a group, as blue pills (ParticipantPillChat*)
        Flow {
            id: people
            visible: view.group && view.showPeople
            // (a channel's people go in the panel on the right)
            x: 13; y: 89
            width: parent.width - 28
            spacing: 5
            Repeater {
                model: view.group ? view.current.recipients : []
                Row {
                    id: personPill
                    required property var modelData
                    TapHandler {
                        onTapped: { personMenu.entries = view.store.personEntries(personPill.modelData); personMenu.popupAt(personPill, 0, personPill.height + 1) }
                    }
                    Image { source: view.store.image("ParticipantPillChatLeft") }
                    Image {
                        source: view.store.image("ParticipantPillChatMiddle")
                        width: pillRow.implicitWidth + 2
                        fillMode: Image.Stretch
                        Row {
                            id: pillRow
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: 4
                            Image {
                                anchors.verticalCenter: parent.verticalCenter
                                source: view.store.presenceImage(view.store.presence[modelData.id] ?? "offline")
                            }
                            Text {
                                anchors.verticalCenter: parent.verticalCenter
                                text: modelData.name
                                font.family: view.uiFont; font.pixelSize: 12
                                color: "black"
                            }
                            Canvas {
                                anchors.verticalCenter: parent.verticalCenter
                                width: 8; height: 5
                                onPaint: {
                                    const c = getContext("2d")
                                    c.fillStyle = "black"
                                    c.beginPath(); c.moveTo(0, 0); c.lineTo(8, 0); c.lineTo(4, 5); c.closePath(); c.fill()
                                }
                            }
                        }
                    }
                    Image { source: view.store.image("ParticipantPillChatRight") }
                }
            }
        }
    }

    // --- the chat
    // Its page is a whole Chromium renderer (about 200 MB), so it is there only while it can be
    // seen: a minute after the window hides, or another page shows, it is let go, and it is made
    // again from the kept messages when the conversation comes back.
    Loader {
        id: chat
        readonly property bool seen: view.visible && !!view.Window.window && view.Window.window.visible
        onSeenChanged: if (seen) { letGo.stop(); active = true } else letGo.restart()
        Component.onCompleted: active = seen
        active: false
        y: view.inCall ? callPanel.height : header.height
        width: parent.width - (members.visible ? members.width : 0)
        height: parent.height - y - input.height - replyBar.height
        // by name, so that a build without WebEngine never loads its library
        // (a build from before the choice existed has no webChat: it is a web one)
        readonly property url chatSource: typeof webChat === "undefined" || webChat ? "ChatView.qml" : "NativeChatView.qml"
        onActiveChanged: if (active) setSource(chatSource, { store: view.store }); else source = ""
        Binding {
            target: chat.item
            property: "channel"
            value: view.store.page === "conversation" ? view.store.openChannel : ""
            when: chat.item !== null
        }
        Connections {
            target: chat.item
            function onMessageMenu(message, selection, link, at) {
                messageMenu.message = message
                messageMenu.selection = selection
                messageMenu.link = link
                messageMenu.popupAt(chat, at.x, at.y)
            }
        }
    }
    Timer { id: letGo; interval: 60000; onTriggered: if (!chat.seen) chat.active = false }
    MembersPanel {
        id: members
        visible: view.channel && view.showPeople
        store: view.store
        channel: visible ? view.store.openChannel : ""
        anchors.right: parent.right
        y: chat.y
        width: 210
        height: chat.height
    }

    // files dropped on the conversation are sent, as Skype sent them
    DropArea {
        anchors.fill: chat
        enabled: view.canWrite
        onDropped: drop => {
            for (const url of drop.urls) view.store.sendFile(view.store.openChannel, url.toString(), "")
            drop.accept()
        }
        Rectangle {
            anchors.fill: parent
            visible: parent.containsDrag
            color: "#203d80df"
            border.color: "#3d80df"; border.width: 2
        }
    }
    // the desktop's own Open dialog (Mavernix's Finder); Qt's own only if the portal isn't there
    property string sendingTo: ""
    function chooseFiles() {
        sendingTo = view.store.openChannel
        core.chooseFiles("Send File")
    }
    Connections {
        target: core
        function onFilesChosen(paths) {
            if (view.sendingTo === "") return
            if (paths.length === 1 && paths[0] === "!portal") { files.open(); return }
            for (const path of paths) view.store.sendFile(view.sendingTo, path, "")
            view.sendingTo = ""
        }
    }
    FileDialog {
        id: files
        title: "Send File"
        fileMode: FileDialog.OpenFiles
        onAccepted: { for (const url of selectedFiles) view.store.sendFile(view.sendingTo, url.toString(), ""); view.sendingTo = "" }
    }

    // a new thread's name; from a message, or on its own
    MacSheet { id: threadSheet; parent: view; store: view.store }
    function askThread(message) {
        const channel = store.openChannel
        const words = (message?.text ?? "").replace(/\s+/g, " ").trim().slice(0, 40)
        threadSheet.ask("Enter thread name:", words, "OK", name => store.newThread(channel, name, message?.id))
    }
    // a forum: its posts, in place of the chat and the message field
    Loader {
        id: forumPage
        z: 1
        active: view.forum
        x: 0; y: header.height
        width: parent.width; height: parent.height - y
        source: active ? "ForumView.qml" : ""
        onLoaded: item.store = view.store
    }

    // a message's menu: Reply, Quote, Edit and Remove for your own, Copy
    MacMenu {
        id: messageMenu
        property var message: null
        property string selection: ""
        property string link: ""
        readonly property bool own: !!message && !!view.store.me && message.author.id === view.store.me.id
        readonly property bool real: !!message && !message.pending && !message.localKind && !String(message.id).startsWith("echo")
        entries: [
            { text: "Reply", enabled: real,
              action: () => { view.store.editing = null; view.store.replying = messageMenu.message; field.forceActiveFocus() } },
            { text: "Add Reaction…", enabled: real,
              action: () => { reactionPicker.message = messageMenu.message; reactionPicker.x = messageMenu.x; reactionPicker.y = Math.max(0, messageMenu.y - 120); reactionPicker.open() } },
            { text: "Start Thread…", visible: view.threaded, enabled: real && !message.thread, action: () => view.askThread(messageMenu.message) },
        { text: "Quote", enabled: !!message,
              action: () => {
                  const said = messageMenu.selection || messageMenu.message.text || ""
                  field.text = said.split("\n").map(line => "> " + line).join("\n") + "\n" + field.text
                  field.cursorPosition = field.text.length
                  field.forceActiveFocus()
              } },
            "-",
            { text: "Edit Message", enabled: own && real && message.kind === 0,
              action: () => view.startEditing(messageMenu.message) },
            { text: "Remove Message", enabled: own && real,
              action: () => view.store.deleteMessage(messageMenu.message) },
            "-",
            { text: "Copy", shortcut: "⌘C", enabled: selection !== "" || !!message,
              action: () => core.copy(messageMenu.selection || messageMenu.message.text || "") },
            { text: "Copy Link", visible: link !== "", action: () => core.copy(messageMenu.link) },
        ]
    }
    // what the menu bar asks of the open conversation
    Connections {
        target: view.store
        enabled: view.visible
        function onSendFileAsked() { view.chooseFiles() }
        function onAddPeopleAsked() { addPeople.open() }
        function onEditLastAsked() {
            const list = view.store.messages[view.store.openChannel] ?? []
            const mine = list.slice().reverse().find(m => view.store.me && m.author.id === view.store.me.id && !m.pending && m.kind === 0 && !m.localKind)
            if (mine) view.startEditing(mine)
        }
    }
    // testing (DIALTONE_SHOT_WINDOW=menu): a message's menu open over the chat
    Timer {
        running: shotWindow === "menu" && view.visible
        interval: 6000
        onTriggered: {
            const list = view.store.messages[view.store.openChannel] ?? []
            messageMenu.message = list[list.length - 1] ?? null
            messageMenu.popupAt(chat, 120, 120)
        }
    }
    // a reaction: Skype's emoticons that Discord knows as emoji
    EmoticonPicker {
        id: reactionPicker
        property var message: null
        store: view.store
        only: Object.keys(view.store.emoticonEmoji)
        onPicked: (shortcut, id) => {
            const emoji = view.store.emoticonEmoji[id]
            if (message && emoji) view.store.react(message, emoji, "", true)
        }
    }
    function startEditing(message) {
        view.store.replying = null
        view.store.editing = message
        field.text = message.text
        field.cursorPosition = field.text.length
        field.forceActiveFocus()
    }

    // over the message field: what's being answered or changed, with its ✕
    Rectangle {
        id: replyBar
        visible: !!view.store.replying || !!view.store.editing
        anchors.bottom: input.top
        width: parent.width
        height: visible ? 26 : 0
        color: "#eef3f9"
        Rectangle { width: parent.width; height: 1; color: "#cfd9e5" }
        Text {
            x: 14; anchors.verticalCenter: parent.verticalCenter
            width: parent.width - 50
            elide: Text.ElideRight
            textFormat: Text.StyledText
            text: view.store.editing ? "<b>Editing message</b> — Return saves, Esc cancels"
                : view.store.replying ? "<b>Replying to " + view.store.replying.author.name + "</b>  " + (view.store.replying.text ?? "").replace(/[<>&]/g, "").slice(0, 80) : ""
            font.family: view.uiFont; font.pixelSize: 11
            color: "#4a5868"
        }
        Text {
            anchors.right: parent.right; anchors.rightMargin: 14
            anchors.verticalCenter: parent.verticalCenter
            text: "✕"
            font.pixelSize: 12; color: "#7b8794"
            MouseArea { anchors.fill: parent; anchors.margins: -5; onClicked: view.cancelReplyOrEdit() }
        }
    }
    function cancelReplyOrEdit() {
        if (view.store.editing) field.text = ""
        view.store.editing = null
        view.store.replying = null
    }

    // --- the message field
    Rectangle {
        id: input
        anchors.bottom: parent.bottom
        width: parent.width
        height: Math.min(130, Math.max(46, field.contentHeight + 22))
        gradient: Gradient {
            GradientStop { position: 0; color: "#f1f1f1" }
            GradientStop { position: 1; color: "#e3e3e3" }
        }
        Rectangle { width: parent.width; height: 1; color: "#c4c4c4" }

        // the round button on the left (Skype's SMS switch; here: what to send, later files)
        Image {
            x: 12
            anchors.verticalCenter: parent.verticalCenter
            source: view.store.image("SMSOff")
            opacity: view.canWrite ? 0.85 : 0.4
            MouseArea { anchors.fill: parent; enabled: view.canWrite; onClicked: view.chooseFiles() }
            ToolTip.visible: fileHover.hovered
            ToolTip.text: "Send a file"
            HoverHandler { id: fileHover }
        }
        Rectangle {
            id: box
            x: 46
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - 12
            height: parent.height - 16
            radius: 3
            color: "white"
            border.color: field.activeFocus ? "#7aa2d6" : "#a9a9a9"
            Flickable {
                id: scroller
                x: 6; y: 4
                width: parent.width - 40
                height: parent.height - 8
                contentHeight: field.contentHeight
                clip: true
                TextEdit {
                    id: field
                    width: scroller.width
                    wrapMode: TextEdit.Wrap
                    font.family: view.uiFont; font.pixelSize: 13
                    color: "#1e1e1e"
                    selectByMouse: true
                    property double lastTyping: 0
                    Keys.onReturnPressed: event => {
                        if (event.modifiers & Qt.ShiftModifier || !view.store.prefs.sendWithEnter) { event.accepted = false; return }
                        const text = field.text.trim()
                        if (view.store.editing) {
                            if (text !== "" && text !== view.store.editing.text) view.store.editMessage(view.store.editing, text)
                            view.store.editing = null
                            field.text = ""
                        } else if (text !== "") {
                            view.store.sendText(view.store.openChannel, text)
                            field.text = ""
                        }
                    }
                    Keys.onEscapePressed: view.cancelReplyOrEdit()
                    // ↑ in an empty field changes your last message, as Skype did
                    Keys.onUpPressed: event => {
                        if (field.text !== "") { event.accepted = false; return }
                        const list = view.store.messages[view.store.openChannel] ?? []
                        const mine = list.slice().reverse().find(m => view.store.me && m.author.id === view.store.me.id && !m.pending && m.kind === 0 && !m.localKind)
                        if (mine) view.startEditing(mine)
                        else event.accepted = false
                    }
                    onTextChanged: {
                        if (text !== "" && view.store.prefs.sendTyping && Date.now() - lastTyping > 8000) {
                            lastTyping = Date.now()
                            core.send({ cmd: "typing", channel: view.store.openChannel })
                        }
                    }
                }
            }
            // the emoticon menu (EmoticonMenu: a smiley and its arrow)
            Image {
                anchors.right: parent.right; anchors.rightMargin: 7
                anchors.verticalCenter: parent.verticalCenter
                source: view.store.image(emoticonArea.pressed || picker.visible ? "EmoticonMenuDown" : "EmoticonMenu")
                MouseArea { id: emoticonArea; anchors.fill: parent; onClicked: picker.open() }
                EmoticonPicker {
                    id: picker
                    store: view.store
                    x: parent.width - width + 6
                    y: -height - 8
                    onPicked: shortcut => {
                        const at = field.cursorPosition
                        const before = field.text.slice(0, at)
                        const spaced = (before === "" || /\s$/.test(before) ? "" : " ") + shortcut + " "
                        field.insert(at, spaced)
                        field.forceActiveFocus()
                    }
                }
            }
        }
    }
}
