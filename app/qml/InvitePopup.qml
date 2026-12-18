// Join a Server: an invite link or code; what it leads to (the server's picture, name and
// what it says of itself); Join. Opened from the sidebar's SERVERS, the menu bar, or an
// invite link in a conversation.

import QtQuick
import QtQuick.Controls.Basic

Popup {
    id: popup
    required property var store
    readonly property var invite: store.invite
    width: 340
    height: 230
    modal: true
    anchors.centerIn: Overlay.overlay
    padding: 16
    closePolicy: Popup.CloseOnEscape | Popup.CloseOnPressOutside
    onOpened: { if (!store.invite) code.text = ""; code.forceActiveFocus() }
    onClosed: if (store.invite && !store.invite.joining) store.invite = null
    background: Rectangle { radius: 6; color: "#ececec"; border.color: "#9a9a9a" }

    contentItem: Item {
        Text { text: "Join a Server"; font.family: Theme.ui; font.pixelSize: 14; font.bold: true; color: "#222" }
        Text { y: 26; text: "Invite link or code:"; font.family: Theme.ui; font.pixelSize: 12; color: "#444" }
        Rectangle {
            y: 44; width: parent.width - 80; height: 22
            color: "white"; border.color: code.activeFocus ? "#7aa2d6" : "#a9a9a9"
            TextInput {
                id: code
                anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                verticalAlignment: TextInput.AlignVCenter
                font.family: Theme.ui; font.pixelSize: 12
                clip: true
                text: popup.invite?.code ?? ""
                Keys.onReturnPressed: look.clicked()
            }
        }
        PillButton {
            id: look
            anchors.right: parent.right; y: 44
            store: popup.store
            label: "Look"
            active: code.text.trim() !== ""
            onClicked: popup.store.lookAtInvite(code.text.trim())
        }

        // what the invite leads to
        Item {
            y: 80; width: parent.width; height: 90
            visible: !!popup.invite
            Rectangle {
                width: 56; height: 56; radius: 10; color: "#8a95a3"; clip: true
                visible: !popup.invite?.busy && !popup.invite?.error
                Image {
                    anchors.fill: parent
                    source: popup.invite?.icon && popup.invite.icon.startsWith("http") ? popup.invite.icon : ""
                    fillMode: Image.PreserveAspectCrop
                }
            }
            Column {
                x: popup.invite?.busy || popup.invite?.error ? 0 : 68
                width: parent.width - x
                spacing: 3
                Text {
                    width: parent.width; elide: Text.ElideRight
                    text: popup.invite?.busy ? "Looking…" : popup.invite?.error ? popup.invite.error : (popup.invite?.name ?? "")
                    font.family: Theme.ui; font.pixelSize: 13; font.bold: !popup.invite?.error
                    color: popup.invite?.error ? "#c0392b" : "#222"
                    wrapMode: Text.Wrap
                }
                Text {
                    width: parent.width; maximumLineCount: 3; elide: Text.ElideRight; wrapMode: Text.Wrap
                    visible: !popup.invite?.error
                    text: popup.invite?.about ?? ""
                    font.family: Theme.ui; font.pixelSize: 11; color: "#666"
                }
            }
        }

        Row {
            anchors.right: parent.right; anchors.bottom: parent.bottom
            spacing: 6
            PillButton { store: popup.store; label: "Cancel"; onClicked: popup.close() }
            PillButton {
                store: popup.store
                label: popup.invite?.joining ? "Joining…" : "Join"
                active: !!popup.invite && !popup.invite.busy && !popup.invite.error && !popup.invite.joining
                onClicked: popup.store.joinInvite()
            }
        }
    }
    // joined: the popup goes
    Connections {
        target: popup.store
        function onInviteChanged() { if (popup.visible && popup.store.invite === null) popup.close() }
    }
}
