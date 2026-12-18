// Skype's menu bar (reference/34): Skype, File, Edit, View, Contacts, Conversations, Call,
// Window, Help. On Mavernix it goes to the global menu bar (Mavernix adds Quit under Skype).
// Keys the window already takes (Return, arrows, Esc) aren't given here: two shortcuts on one
// key cancel each other out in Qt.

import QtQuick
import Qt.labs.platform as Platform

Platform.MenuBar {
    id: bar

    required property var store
    required property var host
    readonly property bool inConversation: store.page === "conversation" && !!store.conversation(store.openChannel)
    readonly property var current: store.conversation(store.openChannel)

    function focused(action) {
        const item = host.activeFocusItem
        if (item && typeof item[action] === "function") item[action]()
    }

    Platform.Menu {
        title: bar.store.appName
        Platform.MenuItem { text: ("About " + bar.store.appName); onTriggered: bar.store.showPreferences("about") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Preferences…"; shortcut: "Ctrl+,"; onTriggered: bar.store.showPreferences("general") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Sign Out"; enabled: bar.store.state === "ready"; onTriggered: bar.store.signOut() }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: ("Quit " + bar.store.appName); shortcut: "Ctrl+Q"; role: Platform.MenuItem.QuitRole; onTriggered: bar.store.quit() }
    }

    Platform.Menu {
        title: "File"
        Platform.MenuItem {
            text: "Send File…"; shortcut: "Ctrl+Shift+F"
            enabled: bar.inConversation && !bar.current?.echo
            onTriggered: bar.store.sendFileAsked()
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Close Window"; shortcut: "Ctrl+W"; onTriggered: bar.host.close() }
    }

    Platform.Menu {
        title: "Edit"
        Platform.MenuItem { text: "Undo"; onTriggered: bar.focused("undo") }
        Platform.MenuItem { text: "Redo"; onTriggered: bar.focused("redo") }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Cut"; onTriggered: bar.focused("cut") }
        Platform.MenuItem { text: "Copy"; onTriggered: bar.focused("copy") }
        Platform.MenuItem { text: "Paste"; onTriggered: bar.focused("paste") }
        Platform.MenuItem { text: "Select All"; onTriggered: bar.focused("selectAll") }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Edit Last Message"
            enabled: bar.inConversation
            onTriggered: bar.store.editLastAsked()
        }
    }

    Platform.Menu {
        title: "View"
        Platform.MenuItem { text: (bar.store.appName + " Home"); shortcut: "Ctrl+1"; onTriggered: bar.store.page = "home" }
        Platform.MenuItem { text: "Contacts"; shortcut: "Ctrl+2"; onTriggered: bar.store.page = "contacts" }
        Platform.MenuItem { text: "History"; shortcut: "Ctrl+3"; onTriggered: bar.store.page = "history" }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Contacts as Pictures"; checkable: true; checked: bar.store.prefs.contactsGrid
            onTriggered: bar.store.prefs.contactsGrid = true
        }
        Platform.MenuItem {
            text: "Contacts as List"; checkable: true; checked: !bar.store.prefs.contactsGrid
            onTriggered: bar.store.prefs.contactsGrid = false
        }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Show Emoticons"; checkable: true; checked: bar.store.prefs.showEmoticons
            onTriggered: bar.store.prefs.showEmoticons = !bar.store.prefs.showEmoticons
        }
        Platform.MenuItem {
            text: "Animate Emoticons"; checkable: true; checked: bar.store.prefs.animateEmoticons
            onTriggered: bar.store.prefs.animateEmoticons = !bar.store.prefs.animateEmoticons
        }
        Platform.MenuItem {
            text: "Show Role Colours"; checkable: true; checked: bar.store.prefs.roleColors
            onTriggered: bar.store.prefs.roleColors = !bar.store.prefs.roleColors
        }
    }

    Platform.Menu {
        title: "Contacts"
        Platform.MenuItem { text: "Add Contact…"; onTriggered: { bar.store.page = "contacts"; bar.store.addContactAsked() } }
        Platform.MenuItem { text: "Echo / Sound Test Service"; onTriggered: bar.store.open(bar.store.echoId) }
        Platform.MenuItem { text: "Join a Server…"; onTriggered: { bar.store.invite = null; bar.store.inviteAsked() } }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: bar.store.requests.length ? "Contact Requests (" + bar.store.requests.length + ")" : "Contact Requests"
            enabled: bar.store.requests.length > 0
            onTriggered: bar.store.page = "contacts"
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "View Profile"; enabled: bar.inConversation && bar.current?.kind === "direct"; onTriggered: bar.store.showProfile(bar.current.recipients[0].id) }
        Platform.MenuItem { text: "My Profile"; onTriggered: bar.store.showProfile(bar.store.me?.id ?? "") }
    }

    Platform.Menu {
        title: "Conversations"
        Platform.MenuItem {
            text: "Add People…"; shortcut: "Ctrl+Shift+A"
            enabled: bar.inConversation && bar.current?.kind !== "channel" && !bar.current?.echo
            onTriggered: bar.store.addPeopleAsked()
        }
        Platform.MenuItem {
            text: bar.store.isFavorite(bar.store.openChannel) ? "Remove from Favorites" : "Add to Favorites"
            enabled: bar.inConversation
            onTriggered: bar.store.toggleFavorite(bar.store.openChannel)
        }
        Platform.MenuItem {
            text: "Mark as Read"
            enabled: bar.inConversation
            onTriggered: bar.store.markRead(bar.store.openChannel)
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Previous Conversation"; shortcut: "Ctrl+["; onTriggered: bar.store.stepConversation(-1) }
        Platform.MenuItem { text: "Next Conversation"; shortcut: "Ctrl+]"; onTriggered: bar.store.stepConversation(1) }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Leave Conversation"
            enabled: bar.inConversation && bar.current?.kind === "group"
            onTriggered: core.send({ cmd: "leave_group", channel: bar.store.openChannel })
        }
    }

    Platform.Menu {
        title: "Call"
        Platform.MenuItem {
            text: "Call"; shortcut: "Ctrl+Shift+R"
            enabled: bar.inConversation && !bar.store.activeCall
            onTriggered: bar.store.startCall(bar.store.openChannel)
        }
        Platform.MenuItem { text: "Answer"; enabled: bar.store.incomingChannel !== ""; onTriggered: bar.store.answer() }
        Platform.MenuItem { text: "Decline"; enabled: bar.store.incomingChannel !== ""; onTriggered: bar.store.decline() }
        Platform.MenuItem { text: "Hang Up"; enabled: !!bar.store.activeCall; onTriggered: bar.store.hangUp() }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Mute Microphone"; shortcut: "Ctrl+Shift+M"
            checkable: true; checked: bar.store.activeCall?.muted ?? false
            enabled: !!bar.store.activeCall
            onTriggered: bar.store.setMuted(!(bar.store.activeCall?.muted ?? false))
        }
        Platform.MenuItem {
            text: "Show Call"
            enabled: !!bar.store.activeCall
            onTriggered: { bar.store.openChannel = bar.store.activeCall.channel; bar.store.page = "call" }
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Audio Settings…"; onTriggered: bar.store.showPreferences("av") }
    }

    Platform.Menu {
        title: "Window"
        Platform.MenuItem { text: "Minimise"; shortcut: "Ctrl+M"; onTriggered: bar.host.showMinimized() }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: bar.store.appName; onTriggered: bar.store.showMain() }
    }

    Platform.Menu {
        title: "Help"
        Platform.MenuItem { text: "Show the Core's Log"; onTriggered: Qt.openUrlExternally("file://" + core.logPath()) }
        Platform.MenuItem { text: "Discord Status"; onTriggered: Qt.openUrlExternally("https://discordstatus.com") }
    }
}
