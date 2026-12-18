// Skype's status item in the menu bar: the logo with your presence in the corner; its menu
// sets your status, opens Skype, and quits.

import QtQuick
import Qt.labs.platform as Platform

Platform.SystemTrayIcon {
    id: tray

    required property var store
    readonly property int waiting: Object.values(store.unread).reduce((sum, n) => sum + n, 0)

    visible: store.prefs.showInMenuBar && (store.state === "ready" || store.state === "connecting")
    icon.source: store.extra((store.prefs.skypeName ? "TraySkype-" : "Tray-") + (store.state === "ready" ? store.myStatus : "plain"))
    tooltip: tray.store.appName + (store.me ? " — " + store.me.name + " (" + store.statusTitle(store.myStatus) + ")" : "")
        + (waiting ? " — " + waiting + " unread" : "")

    onActivated: reason => {
        if (reason === Platform.SystemTrayIcon.Trigger || reason === Platform.SystemTrayIcon.DoubleClick) store.showMain()
    }

    menu: Platform.Menu {
        Platform.MenuItem { text: ("Open " + tray.store.appName); onTriggered: tray.store.showMain() }
        Platform.MenuSeparator {}
        Platform.MenuItem {
            text: "Online"; checkable: true; checked: tray.store.myStatus === "online"
            onTriggered: tray.store.setStatus("online")
        }
        Platform.MenuItem {
            text: "Away"; checkable: true; checked: tray.store.myStatus === "idle"
            onTriggered: tray.store.setStatus("idle")
        }
        Platform.MenuItem {
            text: "Do Not Disturb"; checkable: true; checked: tray.store.myStatus === "dnd"
            onTriggered: tray.store.setStatus("dnd")
        }
        Platform.MenuItem {
            text: "Invisible"; checkable: true; checked: tray.store.myStatus === "invisible"
            onTriggered: tray.store.setStatus("invisible")
        }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Hang Up"; visible: !!tray.store.activeCall; onTriggered: tray.store.hangUp() }
        Platform.MenuItem { text: ("Quit " + tray.store.appName); onTriggered: tray.store.quit() }
    }
}
