// Skype 6's sidebar (reference/10, 12, 16, 17, 21): a Mac source list. Skype Home and
// Contacts at the top; then FAVORITES (starred conversations), RECENT (the conversations,
// newest first, with blue counts of unread messages), SERVERS (Discord's servers, each
// opening to its channels as a folder does in the Finder), and History at the end.
// Compact 20-pt rows; the chosen one in the source list's blue-grey gradient, white and bold.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: sidebar

    required property var store
    property string filter: ""
    // server id -> open
    property var expanded: ({})

    // the source list's background, lighter at the top (reference/vm/fake)
    gradient: Gradient {
        GradientStop { position: 0; color: "#e8ecf1" }
        GradientStop { position: 1; color: "#d4dae2" }
    }
    readonly property string uiFont: Theme.ui

    function toggle(id) {
        const next = Object.assign({}, expanded)
        next[id] = !next[id]
        expanded = next
    }

    // a server's channel opened elsewhere shows where it is
    Connections {
        target: sidebar.store
        function onOpenChannelChanged() {
            const place = sidebar.store.serverChannels[sidebar.store.openChannel]
            if (place && !sidebar.expanded[place.server.id]) sidebar.toggle(place.server.id)
        }
    }

    readonly property var rows: {
        const wanted = filter.toLowerCase()
        const match = text => wanted === "" || text.toLowerCase().includes(wanted)
        const rows = [
            { type: "item", id: "home", title: (sidebar.store.appName + " Home"), icon: "SourceSkypeHomeCompact" },
            { type: "item", id: "contacts", title: "Contacts", icon: "SourceContactsCompact" },
        ]
        // CURRENT CALLS (reference/12, 29): each call with its time and a red end button
        if (store.calls.length) {
            rows.push({ type: "header", title: "CURRENT CALLS" })
            for (const call of store.calls)
                // not the call itself: it changes whenever someone speaks
                rows.push({ type: "call", id: call.channel, title: call.name, started: call.started })
        }
        const conversationRow = c => ({ type: "conversation", id: c.id, title: store.title(c) })
        const favorites = store.conversations.filter(c => store.isFavorite(c.id) && match(store.title(c)))
        if (favorites.length) {
            rows.push({ type: "header", title: "FAVORITES" })
            rows.push(...favorites.map(conversationRow))
        }
        const recent = store.conversations.filter(c => !store.isFavorite(c.id) && match(store.title(c)) && (wanted !== "" || !store.isCleared(c))).slice(0, 40)
        if (recent.length || store.drafting) {
            rows.push({ type: "header", title: "RECENT" })
            // File › New Conversation, until someone is added to it
            if (store.drafting) rows.push({ type: "conversation", id: store.draftId, title: "Untitled" })
            rows.push(...recent.map(conversationRow))
        }
        const servers = []
        for (const server of store.servers) {
            const serverMatches = match(server.name)
            const channels = []
            for (const category of server.categories)
                for (const channel of category.channels)
                    if (serverMatches || match(channel.name)) channels.push(channel)
            if (!serverMatches && channels.length === 0) continue
            // a search finds channels inside servers it doesn't name: those show opened
            const searched = wanted !== "" && !serverMatches
            servers.push({ type: "server", id: server.id, title: server.name, icon: server.icon ?? "", searched: searched })
            // every channel is listed; a closed server's are folded away (so opening one
            // doesn't rebuild the list and move it back to the top)
            for (const c of channels) {
                servers.push({ type: "channel", id: c.id, title: c.name, kind: c.kind, server: server.id, searched: searched })
                // under a channel: the threads you are in, and the one you are looking at
                for (const t of store.threads[c.id] ?? [])
                    if (t.joined || t.id === store.openChannel)
                        servers.push({ type: "channel", thread: true, id: t.id, title: t.name, kind: t.kind, server: server.id, searched: searched })
            }
        }
        // PHONE: the phone's text conversations, through KDE Connect
        if (phone.device.id) {
            const threads = store.smsList.filter(t => match(store.smsName(t.address))).slice(0, 15)
            rows.push({ type: "header", title: "PHONE — " + (phone.device.name ?? "").toUpperCase() })
            rows.push(...threads.map(t => ({ type: "conversation", id: "sms:" + t.thread, title: store.smsName(t.address) })))
        }
        if (servers.length) {
            rows.push({ type: "header", title: "SERVERS" })
            rows.push(...servers)
        }
        rows.push({ type: "space" })
        rows.push({ type: "item", id: "history", title: "History", icon: "SourceHistoryCompact" })
        return rows
    }

    // Discord's unread state summed per server: server id -> [unread, mentions]
    readonly property var serverUnread: {
        const sums = {}
        const all = store.discordUnread
        for (const channel in all) {
            const where = store.serverChannels[channel]
            if (!where) continue
            const sum = sums[where.server.id] ?? [false, 0]
            sums[where.server.id] = [sum[0] || all[channel][0], sum[1] + all[channel][2]]
        }
        return sums
    }

    // the calls' times tick while there are calls
    property double now: Date.now()
    Timer { interval: 1000; repeat: true; running: sidebar.store.calls.length > 0; onTriggered: sidebar.now = Date.now() }
    function callClock(started) {
        const seconds = Math.max(0, Math.floor((now - (started || now)) / 1000))
        const two = n => (n < 10 ? "0" : "") + n
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" : "") + two(Math.floor(seconds / 60) % 60) + ":" + two(seconds % 60)
    }

    function isOpen(row) {
        const server = row.type === "server" ? row.id : row.server
        return expanded[server] === true || row.searched === true
    }

    function chosen(row) {
        if (row.type === "item") return store.page === row.id
        if (row.type === "call") return store.page === "call"
        if (row.type === "conversation" || row.type === "channel") return store.page === "conversation" && store.openChannel === row.id
        return false
    }

    // the rows the list shows: set from `rows` here, with the scroll position kept across
    // only when they really changed: a new model resets the list (and its place)
    property var shownRows: []
    property string shownKey: ""
    onRowsChanged: {
        const key = JSON.stringify(rows)
        if (key === shownKey) return
        shownKey = key
        const keep = list.contentY
        shownRows = rows
        list.contentY = Math.max(0, Math.min(keep, list.contentHeight - list.height))
        Qt.callLater(() => list.contentY = Math.max(0, Math.min(keep, list.contentHeight - list.height)))
    }
    Component.onCompleted: { shownKey = JSON.stringify(rows); shownRows = rows }

    // a server's menu
    MacMenu { id: serverMenu; parent: Overlay.overlay; width: 160 }
    MacSheet { id: leaveSheet; parent: Overlay.overlay; store: sidebar.store }
    // its owner can't leave it, and an older core can't do it: no menu then
    function canLeave(server) {
        return sidebar.store.features.includes("leave_server") && sidebar.store.servers.some(s => s.id === server && s.can_leave === true)
    }
    function askLeave(server, name) {
        leaveSheet.confirm("Are you sure you want to leave “" + name + "”?", "You will need a new invite to come back.", "Leave",
                           () => sidebar.store.leaveServer(server))
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.topMargin: 7
        clip: true
        model: sidebar.shownRows
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}

        delegate: Item {
            id: row
            required property var modelData
            readonly property bool chosen: sidebar.chosen(modelData)
            // a closed server's channels fold to nothing
            readonly property bool folded: modelData.type === "channel" && !sidebar.isOpen(modelData)
            // status and unread count come from the store, so they don't rebuild the list
            // a conversation's count; a channel's or server's mentions of you; your contact requests
            readonly property int unread: modelData.type === "conversation" ? (sidebar.store.unread[modelData.id] ?? 0)
                : modelData.type === "channel" ? (sidebar.store.discordUnread[modelData.id]?.[2] ?? 0)
                : modelData.type === "server" ? (sidebar.serverUnread[modelData.id]?.[1] ?? 0)
                : modelData.type === "item" && modelData.id === "contacts" ? sidebar.store.requests.filter(r => r.incoming).length
                : 0
            // something new to read: the name in bold, as Discord's white
            readonly property bool fresh: modelData.type === "channel" ? (sidebar.store.discordUnread[modelData.id]?.[0] ?? false)
                : modelData.type === "server" ? (sidebar.serverUnread[modelData.id]?.[0] ?? false) : false
            // who is in a voice channel, listed under it
            readonly property var inside: modelData.type === "channel" ? (sidebar.store.rooms[modelData.id] ?? []) : []
            readonly property string status: modelData.type === "conversation" ? sidebar.store.statusOf(sidebar.store.conversation(modelData.id)) : ""
            width: list.width
            // reference/vm/fake: rows 20, a section's head 27, a call 36 (name and time), 8 before History
            readonly property int rowHeight: modelData.type === "call" ? 36 : 20
            height: folded ? 0 : modelData.type === "header" ? 27 : modelData.type === "space" ? 8 : rowHeight + inside.length * 18
            visible: !folded
            clip: true

            // the source list's selection
            Rectangle {
                y: row.modelData.type === "call" ? -1 : 0
                width: parent.width; height: row.rowHeight
                visible: row.chosen
                gradient: Gradient {
                    GradientStop { position: 0; color: "#c3cbe0" }
                    GradientStop { position: 1; color: "#9ba8c5" }
                }
                Rectangle { width: parent.width; height: 1; color: "#bbc5d7" }
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#939fba" }
            }

            // a section's name
            Text {
                visible: row.modelData.type === "header"
                x: 9; y: 10
                text: row.modelData.title ?? ""
                font.family: sidebar.uiFont; font.pixelSize: 11; font.bold: true
                color: "#717d8b"
                style: Text.Raised; styleColor: "#f0f3f6"
            }
            // SERVERS' +: join one by invite
            Text {
                visible: row.modelData.type === "header" && row.modelData.title === "SERVERS"
                anchors.right: parent.right; anchors.rightMargin: 10
                anchors.bottom: parent.bottom; anchors.bottomMargin: 1
                text: "+"
                font.pixelSize: 15; font.bold: true
                color: joinArea.containsMouse ? "#3d5a80" : "#717d8b"
                MouseArea {
                    id: joinArea
                    anchors.fill: parent; anchors.margins: -4
                    hoverEnabled: true
                    onClicked: { sidebar.store.invite = null; sidebar.store.inviteAsked() }
                }
            }

            // the row's picture: a source glyph, presence, a server's picture or a channel's kind
            Item {
                id: glyph
                visible: row.modelData.type !== "header" && row.modelData.type !== "space"
                x: row.modelData.thread ? 49 : row.modelData.type === "channel" ? 33 : row.modelData.type === "server" ? 19 : row.modelData.type === "call" ? 8 : 9
                width: row.modelData.type === "call" ? 18 : 16
                height: row.modelData.type === "call" ? 18 : 16
                y: row.modelData.type === "call" ? 8 : 1
                Image {
                    anchors.centerIn: parent
                    visible: row.modelData.type === "item"
                    source: row.modelData.type === "item" ? sidebar.store.image(row.modelData.icon + (row.chosen ? "Selected" : "")) : ""
                }
                Image {
                    anchors.centerIn: parent
                    visible: row.modelData.type === "call"
                    source: row.modelData.type === "call" ? sidebar.store.image(row.chosen ? "PresenceLiveConversationSelected" : "PresenceLiveConversation") : ""
                }
                Image {
                    anchors.centerIn: parent
                    visible: row.modelData.type === "conversation"
                    source: row.modelData.type === "conversation" ? sidebar.store.presenceImage(row.status) : ""
                }
                Rectangle {
                    anchors.fill: parent
                    visible: row.modelData.type === "server"
                    radius: 4
                    color: "#8a95a3"
                    clip: true
                    Image {
                        anchors.fill: parent
                        visible: row.modelData.type === "server" && (row.modelData.icon ?? "") !== ""
                        source: row.modelData.type === "server" ? (row.modelData.icon ?? "") : ""
                        fillMode: Image.PreserveAspectCrop
                    }
                    Text {
                        anchors.centerIn: parent
                        visible: (row.modelData.icon ?? "") === ""
                        text: (row.modelData.title ?? "").slice(0, 1)
                        color: "white"; font.pixelSize: 9; font.bold: true
                    }
                }
                Image {
                    anchors.centerIn: parent
                    visible: row.modelData.type === "channel"
                    width: 14; height: 14
                    fillMode: Image.PreserveAspectFit
                    source: row.modelData.type === "channel"
                            ? sidebar.store.image(row.modelData.kind === 2 || row.modelData.kind === 13 ? "ContactsVoice" : "ContactsChat") : ""
                    opacity: row.chosen ? 1 : 0.8
                }
            }

            // a server's disclosure triangle, at the left as the Finder's
            Text {
                visible: row.modelData.type === "server"
                x: 7; y: 4
                text: "▶"
                rotation: sidebar.isOpen(row.modelData) ? 90 : 0
                color: row.chosen ? "white" : "#7d8794"
                font.pixelSize: 8
            }

            Text {
                visible: row.modelData.type !== "header" && row.modelData.type !== "space"
                x: row.modelData.type === "call" ? 33 : glyph.x + glyph.width + 7
                y: row.modelData.type === "call" ? 3 : 3
                width: (badge.visible ? badge.x - 6 : row.modelData.type === "call" ? row.width - 40 : row.width - 8) - x
                elide: Text.ElideRight
                text: row.modelData.title ?? ""
                font.family: sidebar.uiFont; font.pixelSize: 11
                font.bold: row.chosen || row.fresh
                color: row.chosen ? "white" : "black"
            }

            // a call's time under its name, counted from when you joined
            Text {
                visible: row.modelData.type === "call"
                x: 32; y: 17
                text: row.modelData.type === "call" ? sidebar.callClock(row.modelData.started) : ""
                font.family: sidebar.uiFont; font.pixelSize: 11
                color: row.chosen ? "white" : "black"
            }
            // a call's red end button (SidebarCallEndButton) and its time under the name
            Image {
                visible: row.modelData.type === "call"
                anchors.right: parent.right; anchors.rightMargin: 6
                y: Math.floor((row.rowHeight - height) / 2) - 1
                source: sidebar.store.image(endArea.pressed ? "SidebarCallEndButtonDown" : "SidebarCallEndButton")
                MouseArea { id: endArea; anchors.fill: parent; onClicked: sidebar.store.hangUp() }
            }

            // unread messages: a blue pill (white with a blue number on the selection)
            Rectangle {
                id: badge
                visible: row.unread > 0
                anchors.right: parent.right; anchors.rightMargin: 6
                y: 2
                height: 14
                width: Math.max(22, count.implicitWidth + 14)
                radius: 7
                color: row.chosen ? "white" : "#a8b8d4"
                Text {
                    id: count
                    anchors.centerIn: parent
                    text: row.unread
                    font.family: sidebar.uiFont; font.pixelSize: 10; font.bold: true
                    color: row.chosen ? "#6f86a6" : "white"
                }
            }

            // the people in a voice channel: picture, name, muted
            Column {
                x: 52; y: 20
                visible: row.inside.length > 0
                Repeater {
                    model: row.inside
                    Row {
                        required property var modelData
                        readonly property var who: modelData.person ?? sidebar.store.person(modelData.user)
                        height: 18
                        spacing: 5
                        Rectangle {
                            anchors.verticalCenter: parent.verticalCenter
                            width: 14; height: 14; radius: 2
                            color: "#bfe3f6"
                            border.width: sidebar.store.speaking.includes(modelData.user) ? 1 : 0
                            border.color: "#5fbf2a"
                            clip: true
                            Image { anchors.fill: parent; source: parent.parent.who?.avatar ?? ""; fillMode: Image.PreserveAspectCrop }
                        }
                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            width: Math.min(implicitWidth, sidebar.width - 100)
                            elide: Text.ElideRight
                            text: parent.who?.name ?? "someone"
                            font.family: sidebar.uiFont; font.pixelSize: 11
                            color: "#4a5563"
                        }
                        // microphone off, camera on, sharing the screen
                        Image { objectName: "muted"; visible: !!modelData.muted; anchors.verticalCenter: parent.verticalCenter; source: sidebar.store.extra("SidebarMuted") }
                        Image { objectName: "camera"; visible: !!modelData.video; anchors.verticalCenter: parent.verticalCenter; source: sidebar.store.image("ContactsVideo") }
                        Image {
                            objectName: "sharing"
                            visible: !!modelData.streaming; anchors.verticalCenter: parent.verticalCenter
                            width: 12; height: 11; mipmap: true; opacity: 0.45
                            source: sidebar.store.image("ScreenShareOff")
                        }
                    }
                }
            }

            MouseArea {
                width: parent.width; height: row.rowHeight
                enabled: row.modelData.type !== "header" && row.modelData.type !== "space"
                acceptedButtons: row.modelData.type === "server" ? Qt.LeftButton | Qt.RightButton : Qt.LeftButton
                onClicked: mouse => {
                    const data = row.modelData
                    if (mouse.button === Qt.RightButton) {
                        if (!sidebar.canLeave(data.id)) return
                        serverMenu.entries = [{ text: "Leave Server…", action: () => sidebar.askLeave(data.id, data.title) }]
                        serverMenu.popupAt(row, mouse.x, mouse.y)
                        return
                    }
                    if (data.type === "item") sidebar.store.page = data.id
                    else if (data.type === "conversation") sidebar.store.open(data.id)
                    else if (data.type === "call") { sidebar.store.open(data.id); sidebar.store.page = "call" }
                    else if (data.type === "server") sidebar.toggle(data.id)
                    else if (data.type === "channel" && (data.kind === 2 || data.kind === 13)) sidebar.store.startCall(data.id)
                    else if (data.type === "channel") sidebar.store.open(data.id)
                }
            }
        }
    }
}
