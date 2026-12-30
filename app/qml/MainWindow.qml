// Skype 6 for Mac's main window (M5Window.nib, laid out as reference/10, 17, 21 show it):
// the strip under the title bar (you, the dial pad, search), the sidebar (a source list:
// Skype Home, Contacts, Favorites, Recent, Servers, History) and on the right what is chosen
// there: Skype Home, the contacts, or a conversation.

import QtQuick
import QtQuick.Window

Window {
    id: window

    required property var store

    title: store.appName
    // test pictures (DIALTONE_SHOT) at the size of the reference shots in reference/vm/fake
    // (850 x 600 under a 68-pt title bar and toolbar: 22 of it is the desktop's title bar)
    width: shotPath !== "" ? 850 : 900
    height: shotPath !== "" ? 646 : 620
    minimumWidth: 700
    minimumHeight: 460
    color: "white"

    // Qt hands the menu to the compositor through the window's surface; made before there is
    // one, that first hand-off is lost. After the first frame (and each time the window shows
    // again) it's handed over again, as Bandstand does.
    AppMenuBar {
        id: menuBar
        store: window.store
        host: window
        window: window
    }
    property bool menuHandedOver: false
    onVisibleChanged: if (visible) menuHandedOver = false
    onFrameSwapped: {
        if (!menuHandedOver) {
            menuHandedOver = true
            menuBar.window = null
            menuBar.window = window
        }
    }

    InvitePopup {
        id: invitePopup
        store: window.store
    }
    Connections {
        target: window.store
        function onInviteAsked() { invitePopup.open() }
    }

    TopBar {
        id: top
        store: window.store
        width: parent.width
    }

    Sidebar {
        id: sidebar
        store: window.store
        y: top.height
        width: 190
        height: parent.height - y
        filter: top.searchText
    }
    Rectangle { x: sidebar.width; y: top.height; width: 1; height: sidebar.height; color: "#a7afb8" }

    // the Dial Pad, at the foot of the sidebar (reference/11)
    DialPad {
        id: dialPad
        visible: shotWindow === "dialpad"
        store: window.store
        x: 0; anchors.bottom: parent.bottom
    }
    Connections {
        target: top
        function onDialpadClicked() { dialPad.visible = !dialPad.visible }
    }

    function toggleDialPad() { dialPad.visible = !dialPad.visible }

    // what the menu bar asks: a question or a name in a sheet under the toolbar, a larger sheet
    MacSheet { id: sheet; parent: under; store: window.store }
    Loader { id: large }
    Connections {
        target: window.store
        function onConfirmAsked(label, detail, okText, done) { sheet.confirm(label, detail, okText, done) }
        function onTextAsked(label, text, okText, done) { sheet.ask(label, text, okText, done) }
        function onSheetAsked(name) {
            large.source = ""
            large.setSource(name + ".qml", { store: window.store, parent: under })
            large.item.open()
        }
        function onSearchAsked() { top.startSearch() }
    }
    // (Safari's too: "+" without Shift)
    Shortcut { sequence: "Ctrl+="; onActivated: window.store.stepTextSize(1) }
    Item { id: under; z: 1; y: top.height; width: parent.width; height: parent.height - y }

    Item {
        id: content
        x: sidebar.width + 1
        y: top.height
        width: parent.width - x
        height: parent.height - y

        ContactsView {
            anchors.fill: parent
            visible: window.store.page === "contacts"
            store: window.store
            filter: top.searchText
        }
        ConversationView {
            anchors.fill: parent
            visible: window.store.page === "conversation" && !!window.store.conversation(window.store.openChannel)
            store: window.store
        }
        CallView {
            anchors.fill: parent
            visible: window.store.page === "call" && !!window.store.activeCall
            store: window.store
        }
        HomeView {
            anchors.fill: parent
            visible: window.store.page === "home"
            store: window.store
        }
        HistoryView {
            anchors.fill: parent
            visible: window.store.page === "history"
            store: window.store
        }
        SearchView {
            anchors.fill: parent
            visible: window.store.page === "search"
            store: window.store
        }
        ProfileView {
            anchors.fill: parent
            visible: window.store.page === "profile"
            store: window.store
        }
    }
}
