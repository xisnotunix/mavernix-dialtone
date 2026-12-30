// Skype 6.1's menu bar (reference/vm/02-menu-*.png, ax-menus.json; Ctrl for Command): Skype, File,
// Edit, View, Contacts, Conversations, Window, Help, with what only Discord has among them. On Mavernix it goes to the global menu bar (Mavernix adds Quit under Skype).
// Keys the window already takes (Return, arrows, Esc) aren't given here: two shortcuts on one
// key cancel each other out in Qt.

import QtQuick
import Qt.labs.platform as Platform

Platform.MenuBar {
    id: bar

    required property var store
    required property var host
    readonly property var current: store.conversation(store.openChannel)
    readonly property bool inConversation: store.page === "conversation" && !!current && !current.draft
    // on Discord (not the echo service or the phone)
    readonly property bool onDiscord: inConversation && !current.echo && !current.sms
    readonly property bool ready: store.state === "ready"
    readonly property bool inCall: !!store.activeCall
    // whom the Contacts menu is about, null for nobody
    readonly property var subject: store.subject
    function can(feature) { return store.features.includes(feature) }

    // a line with a check mark: a click changes the mark by itself, so it is tied to `on` again
    component Marked: Platform.MenuItem {
        property bool on: false
        checkable: true
        checked: on
        onTriggered: checked = Qt.binding(() => on)
    }

    function focused(action) {
        const item = host.activeFocusItem
        if (item && typeof item[action] === "function") item[action]()
    }

    // the message field takes a picture from the clipboard too
    function paste() {
        const item = host.activeFocusItem
        if (!item || typeof item.pastePicture !== "function" || !item.pastePicture()) focused("paste")
    }

    Platform.Menu {
        title: bar.store.appName
        Platform.MenuItem { text: ("About " + bar.store.appName); onTriggered: bar.store.showPreferences("about") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Preferences…"; shortcut: "Ctrl+,"; onTriggered: bar.store.showPreferences("general") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: ("Quit " + bar.store.appName); shortcut: "Ctrl+Q"; role: Platform.MenuItem.QuitRole; onTriggered: bar.store.quit() }
    }

    Platform.Menu {
        title: "File"
        Platform.MenuItem { text: "New Conversation…"; shortcut: "Ctrl+N"; enabled: bar.ready; onTriggered: bar.store.newConversation() }
        Platform.MenuItem { text: "Edit Profile…"; shortcut: "Ctrl+Shift+I"; enabled: bar.ready; onTriggered: bar.store.showProfile(bar.store.me?.id ?? "") }
        Platform.MenuItem { text: "Edit Mood Message…"; enabled: bar.ready; onTriggered: bar.store.openWindow("MoodWindow") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Close Window"; shortcut: "Ctrl+W"; onTriggered: bar.host.close() }
        Platform.MenuSeparator {}
        Platform.Menu {
            title: "Change Status"
            enabled: bar.ready
            Marked { text: "Online"; icon.source: bar.store.image("PresenceOnline"); on: bar.store.myStatus === "online"; onTriggered: bar.store.setStatus("online") }
            Platform.MenuSeparator {}
            Marked { text: "Away"; icon.source: bar.store.image("PresenceAway"); on: bar.store.myStatus === "idle"; onTriggered: bar.store.setStatus("idle") }
            Marked { text: "Do not disturb"; icon.source: bar.store.image("PresenceDoNotDisturb"); on: bar.store.myStatus === "dnd"; onTriggered: bar.store.setStatus("dnd") }
            Marked { text: "Invisible"; icon.source: bar.store.image("PresenceInvisible"); on: bar.store.myStatus === "invisible"; onTriggered: bar.store.setStatus("invisible") }
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Sign Out"; enabled: bar.ready; onTriggered: bar.store.signOut() }
    }

    Platform.Menu {
        title: "Edit"
        Platform.MenuItem { text: "Undo"; onTriggered: bar.focused("undo") }
        Platform.MenuItem { text: "Redo"; onTriggered: bar.focused("redo") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Cut"; onTriggered: bar.focused("cut") }
        Platform.MenuItem { text: "Copy"; onTriggered: bar.focused("copy") }
        Platform.MenuItem { text: "Paste"; onTriggered: bar.paste() }
        Platform.MenuItem { text: "Select All"; onTriggered: bar.focused("selectAll") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Edit Last Message…"; shortcut: "Ctrl+Shift+E"; enabled: bar.inConversation; onTriggered: bar.store.editLastAsked() }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Search Contacts and Messages"; shortcut: "Ctrl+Alt+F"; enabled: bar.ready; onTriggered: bar.store.searchAsked() }
        Platform.Menu {
            title: "Find"
            Platform.MenuItem { text: "Find…"; shortcut: "Ctrl+F"; onTriggered: bar.store.openWindow("FindWindow") }
            Platform.MenuItem { text: "Find Next"; shortcut: "Ctrl+G"; onTriggered: bar.store.find(1) }
            Platform.MenuItem { text: "Find Previous"; shortcut: "Ctrl+Shift+G"; onTriggered: bar.store.find(-1) }
            Platform.MenuItem { text: "Use Selection for Find"; shortcut: "Ctrl+E"; enabled: bar.inConversation; onTriggered: bar.store.selectionAsked(false) }
            Platform.MenuItem { text: "Jump to Selection"; shortcut: "Ctrl+J"; enabled: bar.inConversation; onTriggered: bar.store.selectionAsked(true) }
        }
    }

    Platform.Menu {
        title: "View"
        Marked { text: "as List"; shortcut: "Ctrl+Alt+4"; on: !bar.store.prefs.contactsGrid; onTriggered: bar.store.prefs.contactsGrid = false }
        Marked { text: "as Pictures"; shortcut: "Ctrl+Alt+5"; on: bar.store.prefs.contactsGrid; onTriggered: bar.store.prefs.contactsGrid = true }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Make Text Bigger"; shortcut: "Ctrl++"
            enabled: bar.store.prefs.chatTextSize < bar.store.textSizes[bar.store.textSizes.length - 1]
            onTriggered: bar.store.stepTextSize(1)
        }
        Platform.MenuItem { text: "Make Text Normal Size"; shortcut: "Ctrl+0"; onTriggered: bar.store.prefs.chatTextSize = 13 }
        Platform.MenuItem {
            text: "Make Text Smaller"; shortcut: "Ctrl+-"
            enabled: bar.store.prefs.chatTextSize > bar.store.textSizes[0]
            onTriggered: bar.store.stepTextSize(-1)
        }
        Platform.MenuSeparator {}
        // (Skype's own numbers, Ctrl+1 to 3, are its windows')
        Platform.MenuItem { text: (bar.store.appName + " Home"); shortcut: "Ctrl+Alt+1"; onTriggered: bar.store.page = "home" }
        Platform.MenuItem { text: "Contacts"; shortcut: "Ctrl+Alt+2"; onTriggered: bar.store.page = "contacts" }
        Platform.MenuItem { text: "History"; shortcut: "Ctrl+Alt+3"; onTriggered: bar.store.page = "history" }
        Platform.MenuSeparator {}
        Marked { text: "Show Emoticons"; on: bar.store.prefs.showEmoticons; onTriggered: bar.store.prefs.showEmoticons = !bar.store.prefs.showEmoticons }
        Marked { text: "Animate Emoticons"; on: bar.store.prefs.animateEmoticons; onTriggered: bar.store.prefs.animateEmoticons = !bar.store.prefs.animateEmoticons }
        Marked { text: "Show Role Colours"; on: bar.store.prefs.roleColors; onTriggered: bar.store.prefs.roleColors = !bar.store.prefs.roleColors }
    }

    Platform.Menu {
        title: "Contacts"
        Platform.MenuItem { text: "Add Contact…"; enabled: bar.ready; onTriggered: { bar.store.page = "contacts"; bar.store.addContactAsked() } }
        Platform.MenuItem { text: "Show Profile"; shortcut: "Ctrl+I"; enabled: !!bar.subject && bar.store.page !== "profile"; onTriggered: bar.store.showProfile(bar.subject.id) }
        Platform.MenuItem {
            text: "Rename…"
            visible: bar.can("rename_contact")
            enabled: !!bar.subject && bar.store.isFriend(bar.subject.id)
            onTriggered: bar.store.askRename(bar.subject)
        }
        Platform.MenuSeparator { visible: bar.can("block") || bar.can("remove_friend") }
        Platform.MenuItem {
            readonly property bool undo: !!bar.subject && bar.store.isBlocked(bar.subject.id)
            text: undo ? "Unblock " + bar.subject.name : bar.subject ? "Block " + bar.subject.name + "…" : "Block Contact…"
            visible: bar.can("block")
            enabled: !!bar.subject
            onTriggered: undo ? bar.store.block(bar.subject.id, false) : bar.store.askBlock(bar.subject)
        }
        Platform.MenuItem { text: "Manage Blocked Users…"; visible: bar.can("block"); onTriggered: { bar.store.showMain(); bar.store.sheetAsked("BlockedUsersSheet") } }
        Platform.MenuItem {
            text: "Delete Contact…"
            visible: bar.can("remove_friend")
            enabled: !!bar.subject && bar.store.isFriend(bar.subject.id)
            onTriggered: bar.store.askRemove(bar.subject)
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: bar.store.requests.length ? "Contact Requests (" + bar.store.requests.length + ")" : "Contact Requests"
            enabled: bar.store.requests.length > 0
            onTriggered: bar.store.page = "contacts"
        }
        Platform.MenuItem { text: "Join a Server…"; enabled: bar.ready; onTriggered: { bar.store.invite = null; bar.store.inviteAsked() } }
        Platform.MenuItem { text: "Echo / Sound Test Service"; enabled: bar.ready; onTriggered: bar.store.open(bar.store.echoId) }
    }

    Platform.Menu {
        title: "Conversations"
        Platform.MenuItem {
            text: "Call"; shortcut: "Ctrl+Shift+R"
            enabled: bar.inConversation && !bar.inCall
            onTriggered: bar.store.startCall(bar.store.openChannel)
        }
        Platform.MenuItem { text: bar.inCall ? "End Call and Answer" : "Answer"; visible: bar.store.incomingChannel !== ""; enabled: bar.store.canAnswer; onTriggered: bar.store.answer() }
        Platform.MenuItem { text: "Decline"; visible: bar.store.incomingChannel !== ""; onTriggered: bar.store.decline() }
        Platform.MenuItem { text: "Hang Up"; enabled: bar.inCall; onTriggered: bar.store.hangUp() }
        Marked {
            text: "Mute Microphone"; shortcut: "Ctrl+Shift+M"
            on: bar.store.micOff
            enabled: bar.inCall
            onTriggered: bar.store.setMuted(!bar.store.micOff)
        }
        Marked {
            text: "Turn Sound Off"; shortcut: "Ctrl+Shift+D"
            on: bar.store.activeCall?.deafened ?? false
            enabled: bar.inCall && !bar.store.activeCall.phone && bar.store.activeCall.channel !== bar.store.echoId
            onTriggered: bar.store.setDeafened(!bar.store.activeCall?.deafened)
        }
        Platform.MenuItem {
            text: "Show Call"
            enabled: bar.inCall
            onTriggered: { bar.store.openChannel = bar.store.activeCall.channel; bar.store.page = "call" }
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Increase Volume"; enabled: bar.ready && bar.store.prefs.outputPercent < 200; onTriggered: bar.store.changeVolume(10) }
        Platform.MenuItem { text: "Decrease Volume"; enabled: bar.ready && bar.store.prefs.outputPercent > 0; onTriggered: bar.store.changeVolume(-10) }
        Platform.MenuItem { text: "Audio Settings…"; onTriggered: bar.store.showPreferences("av") }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Send Files…"; shortcut: "Ctrl+Shift+F"
            enabled: bar.inConversation && !bar.current?.echo
            onTriggered: bar.store.sendFileAsked()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Rename…"
            visible: bar.can("rename_group")
            enabled: bar.inConversation && bar.current.kind === "group"
            onTriggered: bar.store.askRenameGroup(bar.current)
        }
        Platform.MenuItem {
            text: "Add People…"; shortcut: "Ctrl+Shift+A"
            enabled: bar.store.page === "conversation" && !!bar.current && bar.current.kind !== "channel" && !bar.current.echo && !bar.current.sms
            onTriggered: bar.store.addPeopleAsked()
        }
        Platform.MenuItem {
            text: bar.store.isFavorite(bar.store.openChannel) ? "Remove from Favorites" : "Add to Favorites"
            enabled: bar.inConversation
            onTriggered: bar.store.toggleFavorite(bar.store.openChannel)
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Notification Settings…"; enabled: bar.onDiscord; onTriggered: bar.store.sheetAsked("NotificationSettingsSheet") }
        Platform.MenuItem {
            text: "Pinned Messages"
            visible: bar.can("pins")
            enabled: bar.inConversation && bar.store.hasPins(bar.store.openChannel)
            onTriggered: bar.store.pinsAsked()
        }
        Platform.MenuItem {
            text: "Leave Conversation…"
            enabled: bar.inConversation && bar.current.kind === "group"
            onTriggered: bar.store.askLeave(bar.current)
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Mark Conversation As Unread"; shortcut: "Ctrl+Shift+U"
            visible: bar.can("unread")
            enabled: bar.onDiscord && !bar.store.isForum(bar.store.openChannel)
            onTriggered: bar.store.markUnread(bar.store.openChannel)
        }
        Platform.MenuItem {
            text: "Mark Conversation As Read"
            enabled: bar.onDiscord
            onTriggered: bar.store.readNow(bar.store.openChannel)
        }
        Platform.MenuItem { text: "Mark All Conversations As Read"; enabled: bar.store.unreadConversations.length > 0; onTriggered: bar.store.markAllRead() }
        Platform.MenuItem { text: "Clear Recent…"; enabled: bar.store.conversations.length > 0; onTriggered: { bar.store.showMain(); bar.store.askClearRecent() } }
        Platform.MenuItem {
            text: "Restore Cleared Conversations"
            visible: bar.store.conversations.some(c => bar.store.isCleared(c))
            onTriggered: bar.store.keepCleared({})
        }
    }

    Platform.Menu {
        title: "Window"
        Platform.MenuItem { text: "Minimize"; shortcut: "Ctrl+M"; onTriggered: bar.host.showMinimized() }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Next Conversation"; shortcut: "Ctrl+]"; enabled: bar.store.conversations.length > 0; onTriggered: bar.store.stepConversation(1) }
        Platform.MenuItem { text: "Previous Conversation"; shortcut: "Ctrl+["; enabled: bar.store.conversations.length > 0; onTriggered: bar.store.stepConversation(-1) }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: bar.store.appName; shortcut: "Ctrl+1"; onTriggered: bar.store.showMain() }
        Platform.MenuItem { text: "Dial Pad"; shortcut: "Ctrl+2"; enabled: bar.ready; onTriggered: { bar.store.showMain(); bar.host.toggleDialPad() } }
        Platform.MenuItem { text: "Contacts Monitor"; shortcut: "Ctrl+3"; enabled: bar.ready; onTriggered: bar.store.openWindow("ContactsMonitor") }
    }

    Platform.Menu {
        title: "Help"
        Platform.MenuItem { text: "Show the Core's Log"; onTriggered: Qt.openUrlExternally("file://" + core.logPath()) }
        Platform.MenuItem { text: "Discord Status"; onTriggered: Qt.openUrlExternally("https://discordstatus.com") }
    }
}
