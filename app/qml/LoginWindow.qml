// Skype 6.1's sign-in window (reference/vm/01-login.png; its page was WebLogin/, whose CSS has
// the measurements): 720×472, the logo at the top, on the left the account and password, on the
// right "Alternatively, sign in with", where Discord has the QR code. Discord's account is an
// email (or phone) and a password; a second step asks for the code of an authenticator app or
// an SMS in place of the two fields.
//
// Its pictures are in assets/login (tools/extract.py). Without them (an older setup.sh) plain
// shapes stand in.

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic

Window {
    id: window

    required property var store
    readonly property bool busy: store.state === "connecting" || store.state === "starting" || working
    property bool working: false
    property bool showingQr: false
    // the code asked for goes by SMS once one was sent
    property bool bySms: false

    title: window.store.appName
    width: 720
    height: 472
    minimumWidth: 720
    maximumWidth: 720
    minimumHeight: 472
    maximumHeight: 472
    color: "#00aff0"

    Connections {
        target: window.store
        function onLoginProblemChanged() {
            window.working = false
            // the code is gone (it ran out, or couldn't be made): its link asks for another
            if (window.store.loginProblem !== "" && !window.store.qr) window.showQr(false)
        }
        function onMfaChanged() { window.working = false; window.bySms = false; code.text = "" }
        function onStateChanged() { if (window.store.state === "connecting") { window.showingQr = false; window.store.qr = null } }
    }

    function signIn() {
        if (busy || !ready) return
        store.loginProblem = ""
        working = true
        if (store.mfa) {
            core.send({ cmd: "mfa", method: bySms ? "sms" : store.mfa.totp ? "totp" : (store.mfa.sms ? "sms" : "backup"), code: code.text })
        } else {
            core.send({ cmd: "login", login: account.text, password: password.text })
        }
    }
    // there is something to send
    readonly property bool ready: store.mfa ? code.text !== "" : account.text !== "" && password.text !== ""
    function showQr(on) {
        if (on === showingQr) return
        showingQr = on
        core.send({ cmd: on ? "qr_start" : "qr_stop" })
        if (on) store.loginProblem = ""
        store.qr = null
    }

    readonly property bool dressed: background.status === Image.Ready
    function picture(name) { return store.assets + "login/" + name + ".png" }
    Image {
        anchors.fill: parent
        visible: !window.dressed
        source: visible ? window.store.image("SignUpBackground1") : ""
    }
    Image { id: background; source: window.picture("background") }

    // --- the page's text: Helvetica, its links and small print Lucida Grande
    component Title: Text {
        color: "#bfebfb"
        font.family: Theme.helvetica; font.pixelSize: 13; font.bold: true
    }
    component Small: Text {
        color: "#bfebfb"
        font.family: Theme.ui; font.pixelSize: 11
    }
    component Link: Text {
        signal clicked()
        color: "white"
        font.family: Theme.ui; font.pixelSize: 11
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: parent.clicked() }
    }
    // one row of a picture that holds several
    component Strip: Item {
        id: strip
        property string name
        property int row: 0
        property bool fromRight: false
        clip: true
        Image {
            x: strip.fromRight ? strip.width - width : 0
            y: -strip.row
            source: window.dressed ? window.picture(strip.name) : ""
        }
    }

    component Field: Item {
        id: field
        property alias text: input.text
        property alias echoMode: input.echoMode
        signal accepted()
        width: 312
        height: 32
        function focusIn() { input.forceActiveFocus() }
        Strip { anchors.fill: parent; name: "inputfields"; row: 64 }
        Rectangle { anchors.fill: parent; visible: !window.dressed; radius: 3; color: "white"; border.color: "#0084b8" }
        TextInput {
            id: input
            x: 7
            width: parent.width - 14
            anchors.verticalCenter: parent.verticalCenter
            activeFocusOnTab: true
            font.family: Theme.helvetica; font.pixelSize: 18
            color: "#333"
            clip: true
            selectByMouse: true
            onAccepted: field.accepted()
        }
    }

    component PageButton: Item {
        id: button
        property string text
        property bool active: true
        signal clicked()
        readonly property int row: !active ? 0 : area.pressed ? 64 : 32
        width: label.implicitWidth + 40
        height: 32
        Strip { width: parent.width - 20; height: 32; name: "buttons"; row: button.row }
        Strip { x: parent.width - 20; width: 20; height: 32; name: "buttons"; row: button.row; fromRight: true }
        Rectangle {
            anchors.fill: parent; visible: !window.dressed
            radius: 5; border.color: "#0092c8"
            color: !button.active ? "#79cff0" : area.pressed ? "#c4c9ca" : "#eeeeee"
        }
        Text {
            id: label
            anchors.centerIn: parent
            text: button.text
            font.family: Theme.helvetica; font.pixelSize: 13; font.bold: true
            color: button.active ? "#666" : "#338aab"
        }
        MouseArea { id: area; anchors.fill: parent; enabled: button.active; onClicked: button.clicked() }
    }

    Strip { visible: window.dressed; x: 283; y: 14; width: 154; height: 77; name: "skypelogo"; row: 1771 }
    Image {
        visible: !window.dressed
        x: 321; y: 14; width: 77; height: 77
        source: visible ? window.store.image("SignUpLogo") : ""
    }

    // --- what went wrong, over both halves; they move down for it
    Rectangle {
        id: problem
        visible: window.store.loginProblem !== ""
        x: 24; y: 104
        width: 672
        height: problemText.implicitHeight + 16
        radius: 4
        color: "#e5f7fd"
        Strip { x: 8; y: 8; width: 16; height: 16; name: "icons"; row: 16 }
        Text {
            id: problemText
            x: 32; y: 8
            width: parent.width - 40
            wrapMode: Text.Wrap
            text: window.store.loginProblem
            lineHeightMode: Text.FixedHeight; lineHeight: 16
            font.family: Theme.helvetica; font.pixelSize: 13
            color: "#636363"
        }
    }

    Item {
        id: page
        y: problem.visible ? problem.height : 0
        width: parent.width
        height: parent.height - y

        // --- the left half: the account and password
        Item {
            visible: !window.store.mfa
            Title { x: 24; y: 123; text: "Email or phone number" }
            Field {
                id: account
                x: 24; y: 144
                onAccepted: password.focusIn()
                Component.onCompleted: focusIn()
            }
            Title { x: 24; y: 187; text: "Password" }
            Link {
                x: 336 - width; y: 187
                text: "Problems signing in?"
                onClicked: Qt.openUrlExternally("https://discord.com/login")
            }
            Field {
                id: password
                x: 24; y: 208
                echoMode: TextInput.Password
                onAccepted: window.signIn()
            }
            // kept: the next start signs in by itself. Not kept: Main.qml has the core forget the session
            Item {
                id: autoSignIn
                readonly property bool checked: window.store.prefs.autoSignIn
                x: 25; y: 252
                width: autoText.x + autoText.width; height: 14
                Image { source: window.store.image(autoSignIn.checked ? "SignUpCheckboxOn" : "SignUpCheckboxOff") }
                Small { id: autoText; x: 20; text: "Sign me in when " + window.store.appName + " starts" }
                MouseArea { anchors.fill: parent; onClicked: window.store.prefs.autoSignIn = !autoSignIn.checked }
            }
        }

        // the second step's code
        Item {
            visible: !!window.store.mfa
            Title { x: 24; y: 123; text: "Two-step verification" }
            Field {
                id: code
                x: 24; y: 144
                onAccepted: window.signIn()
                onVisibleChanged: if (visible) focusIn()
            }
            Small {
                x: 24; y: 187
                width: 312
                wrapMode: Text.Wrap
                text: window.bySms || (window.store.mfa?.sms && !window.store.mfa?.totp) ? "Enter the code Discord sent you by SMS."
                      : window.store.mfa?.totp ? "Enter the 6-digit code of your authenticator app."
                      : "Enter one of your 8-character backup codes."
            }
            Link {
                x: 24; y: 209
                visible: !!window.store.mfa?.sms
                text: window.bySms ? "Send the SMS again" : "Send me an SMS instead"
                onClicked: { window.bySms = true; core.send({ cmd: "sms" }) }
            }
        }

        PageButton {
            id: signInButton
            x: 24; y: 288
            text: window.store.mfa ? "Verify" : "Sign in"
            active: !window.busy && window.ready
            onClicked: window.signIn()
        }
        Title { id: or; anchors.left: signInButton.right; anchors.leftMargin: 6; y: 296; text: "or"; font.bold: false }
        Link {
            anchors.left: or.right; anchors.leftMargin: 8; y: 296
            text: window.store.mfa ? "Start again" : "Create an account"
            font.family: Theme.helvetica; font.pixelSize: 13; font.bold: true
            onClicked: {
                if (window.store.mfa) { window.store.mfa = null; window.store.loginProblem = "" }
                else Qt.openUrlExternally("https://discord.com/register")
            }
        }

        // --- the right half: signing in with the phone
        Item {
            visible: !window.busy && !window.store.mfa
            Title { x: 392; y: 123; text: "Alternatively, sign in with" }
            // (three corners of a code, as big as the page's other icons)
            Rectangle {
                x: 392; y: 153; width: 18; height: 18
                color: "white"
                Repeater {
                    model: [[2, 2], [10, 2], [2, 10]]
                    Rectangle {
                        required property var modelData
                        x: modelData[0]; y: modelData[1]; width: 6; height: 6
                        color: "transparent"; border.color: "#333"
                        Rectangle { anchors.centerIn: parent; width: 2; height: 2; color: "#333" }
                    }
                }
                Rectangle { x: 10; y: 10; width: 2; height: 2; color: "#333" }
                Rectangle { x: 14; y: 10; width: 2; height: 2; color: "#333" }
                Rectangle { x: 12; y: 12; width: 2; height: 2; color: "#333" }
                Rectangle { x: 10; y: 14; width: 2; height: 2; color: "#333" }
                Rectangle { x: 14; y: 14; width: 2; height: 2; color: "#333" }
            }
            Link {
                x: 417; y: 155
                text: "QR code"
                font.family: Theme.helvetica; font.pixelSize: 13; font.bold: true
                onClicked: window.showQr(!window.showingQr)
            }
            Small {
                x: 418; y: 173
                width: 264
                wrapMode: Text.Wrap
                text: !window.showingQr ? "Scan it with Discord on your phone."
                      : window.store.qr?.scanned ? "Scanned by " + window.store.qr.scanned + ". Confirm on the phone."
                      : "In Discord on your phone, go to Settings › Scan QR Code, and point it here."
            }
            Rectangle {
                visible: window.showingQr
                x: 418; y: 206
                width: 164; height: 164
                radius: 4
                color: "white"
                Image {
                    anchors.fill: parent
                    anchors.margins: 4
                    source: window.store.qr?.svg ? "data:image/svg+xml;utf8," + encodeURIComponent(window.store.qr.svg) : ""
                    sourceSize: Qt.size(312, 312)
                }
                BusyIndicator { anchors.centerIn: parent; running: window.showingQr && !window.store.qr?.svg; visible: running }
            }
        }
        // signing in: Skype's ring turns there instead
        Image {
            visible: window.busy
            x: 490; y: 162
            width: 90; height: 90
            source: window.dressed ? window.picture("loader") : window.store.image("SignupActivityIndicator")
            fillMode: Image.PreserveAspectFit
            RotationAnimation on rotation { running: window.busy && window.visible; from: 0; to: 360; duration: 1250; loops: Animation.Infinite }
        }
    }
}
