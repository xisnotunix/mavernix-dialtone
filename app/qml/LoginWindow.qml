// Skype 6's sign-in window (LoginView.nib, 720×420): "Welcome to Skype!" in white on the
// blue background, the account and password fields, Sign In, and on the right the logo.
// Discord's account is an email (or phone) and a password; a second step asks for the
// code of an authenticator app or an SMS. "Sign in with a QR code" shows the code to
// scan with Discord on a phone instead.
//
// The nib's frames count from the bottom (AppKit's way); here y = 420 - y - height.

import QtQuick
import QtQuick.Window
import QtQuick.Controls.Basic

Window {
    id: window

    required property var store
    readonly property bool busy: store.state === "connecting" || store.state === "starting" || working
    property bool working: false
    property bool showingQr: false

    title: window.store.appName
    width: 720
    height: 420
    minimumWidth: 720
    maximumWidth: 720
    minimumHeight: 420
    maximumHeight: 420
    color: "#00aff0"

    Connections {
        target: window.store
        function onLoginProblemChanged() { window.working = false }
        function onMfaChanged() { window.working = false; code.text = "" }
    }

    function signIn() {
        if (busy) return
        store.loginProblem = ""
        working = true
        if (store.mfa) {
            core.send({ cmd: "mfa", method: store.mfa.totp ? "totp" : (store.mfa.sms ? "sms" : "backup"), code: code.text })
        } else {
            core.send({ cmd: "login", login: account.text, password: password.text })
        }
    }

    Image {
        anchors.fill: parent
        source: window.store.image("SignUpBackground1")
    }

    component Label: Text {
        color: "white"
        font.family: Theme.ui
        font.pixelSize: 11
        renderType: Text.NativeRendering
    }

    // a field on Skype's white rounded picture (SignUpTextField, 290×36)
    component Field: Item {
        property alias text: input.text
        property alias echoMode: input.echoMode
        property alias placeholder: hint.text
        signal accepted()
        width: 290
        height: 36
        function focusIn() { input.forceActiveFocus() }
        Image { anchors.fill: parent; source: window.store.image("SignUpTextField") }
        TextInput {
            id: input
            x: 10
            width: parent.width - 20
            anchors.verticalCenter: parent.verticalCenter
            font.family: Theme.ui
            font.pixelSize: 13
            color: "#222"
            clip: true
            selectByMouse: true
            onAccepted: parent.accepted()
            Text {
                id: hint
                anchors.verticalCenter: parent.verticalCenter
                visible: input.text === "" && !input.activeFocus
                color: "#9a9a9a"
                font: input.font
            }
        }
    }

    // Skype's three-part white button (SignUpButtonLeft/Middle/Right, Down when pressed)
    component DialtoneButton: Item {
        id: button
        property string text
        property bool active: true
        signal clicked()
        width: Math.max(121, label.implicitWidth + 40)
        height: 36
        // SignUpButton[Disabled]{Left,Middle,Right}[Down]
        function part(name) {
            return window.store.image("SignUpButton" + (active ? "" : "Disabled") + name + (active && area.pressed ? "Down" : ""))
        }
        Row {
            anchors.fill: parent
            Image { source: button.part("Left"); height: 36 }
            Image { source: button.part("Middle"); width: button.width - 16; height: 36; fillMode: Image.Stretch }
            Image { source: button.part("Right"); height: 36 }
        }
        Text {
            id: label
            anchors.centerIn: parent
            anchors.verticalCenterOffset: -1
            text: button.text
            font.family: Theme.ui
            font.pixelSize: 13
            color: button.active ? "#1a5f86" : "#9ab"
        }
        MouseArea {
            id: area
            anchors.fill: parent
            enabled: button.active
            cursorShape: Qt.PointingHandCursor
            onClicked: button.clicked()
        }
    }

    // --- the left half: the form

    Text {
        x: 57
        y: 420 - 367 - 27
        text: window.store.mfa ? "Two-step verification" : window.showingQr ? "Scan to sign in" : ("Welcome to " + window.store.appName + "!")
        color: "white"
        font.family: Theme.helveticaNeue
        font.bold: true
        font.pixelSize: 22
    }

    // email and password
    Item {
        anchors.fill: parent
        visible: !window.store.mfa && !window.showingQr

        Label { x: 58; y: 420 - 335 - 22 + 6; text: "Email or phone number" }
        Field {
            id: account
            x: 60; y: 420 - 298 - 30
            onAccepted: password.focusIn()
            Component.onCompleted: focusIn()
        }
        Label { x: 58; y: 420 - 265 - 22 + 6; text: "Password" }
        Field {
            id: password
            x: 60; y: 420 - 228 - 32
            echoMode: TextInput.Password
            onAccepted: window.signIn()
        }
        Text {
            x: 174; y: 420 - 270 - 18 + 4
            text: "Forgot your password?"
            color: "white"
            font.family: Theme.ui; font.pixelSize: 11; font.underline: true
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: Qt.openUrlExternally("https://discord.com/login") }
        }
    }

    // the second step's code
    Item {
        anchors.fill: parent
        visible: !!window.store.mfa

        Label {
            x: 58; y: 420 - 335 - 22 + 6
            width: 300
            wrapMode: Text.WordWrap
            text: window.store.mfa?.totp ? "Enter the 6-digit code of your authenticator app."
                  : window.store.mfa?.sms ? "Enter the code Discord sent you by SMS."
                  : "Enter one of your 8-character backup codes."
        }
        Field {
            id: code
            x: 60; y: 420 - 298 - 30
            placeholder: "Code"
            onAccepted: window.signIn()
            onVisibleChanged: if (visible) focusIn()
        }
        Text {
            x: 60; y: 420 - 265 - 22 + 6
            visible: !!window.store.mfa?.sms
            text: "Send me an SMS instead"
            color: "white"
            font.family: Theme.ui; font.pixelSize: 11; font.underline: true
            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: core.send({ cmd: "sms" }) }
        }
    }

    // the QR code
    Item {
        anchors.fill: parent
        visible: window.showingQr && !window.store.mfa

        Rectangle {
            x: 60; y: 76
            width: 168; height: 168
            radius: 6
            color: "white"
            Image {
                anchors.fill: parent
                anchors.margins: 6
                visible: !!window.store.qr?.svg
                source: window.store.qr?.svg ? "data:image/svg+xml;utf8," + encodeURIComponent(window.store.qr.svg) : ""
                sourceSize: Qt.size(312, 312)
                smooth: false
            }
            BusyIndicator { anchors.centerIn: parent; running: !window.store.qr?.svg; visible: running }
        }
        Label {
            x: 244; y: 84
            width: 150
            wrapMode: Text.WordWrap
            font.pixelSize: 12
            text: window.store.qr?.scanned
                  ? "Scanned by " + window.store.qr.scanned + ". Confirm on the phone."
                  : "Open Discord on your phone, go to Settings › Scan QR Code, and point it here."
        }
    }

    // the Sign In button and "Sign me in when Skype starts"
    DialtoneButton {
        x: 60; y: 420 - 132 - 34
        text: window.store.mfa ? "Verify" : "Sign In"
        visible: !window.showingQr || !!window.store.mfa
        active: !window.busy
        onClicked: window.signIn()
    }
    Text {
        x: 200; y: 420 - 132 - 26
        text: window.showingQr ? "‹ Sign in with a password" : "Sign in with a QR code"
        visible: !window.store.mfa
        color: "white"
        font.family: Theme.ui; font.pixelSize: 11; font.underline: true
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: {
                window.showingQr = !window.showingQr
                window.store.loginProblem = ""
                if (window.showingQr) core.send({ cmd: "qr_start" })
                else { core.send({ cmd: "qr_stop" }); window.store.qr = null }
            }
        }
    }
    BusyIndicator {
        x: 60; y: 420 - 27 - 34
        width: 24; height: 24
        running: window.busy
        visible: running
        palette.dark: "white"
    }
    Label {
        x: 92; y: 420 - 27 - 26
        width: 560
        elide: Text.ElideRight
        font.pixelSize: 12
        text: window.store.loginProblem !== "" ? window.store.loginProblem
              : window.store.state === "connecting" ? "Signing in…"
              : window.store.state === "starting" ? "Starting…" : ""
    }

    // --- the right half: the logo, as on Skype's sign-in screen
    Image {
        x: 720 - 60 - 169
        y: 70
        source: window.store.image("SignUpLogo")
        opacity: 0.9
    }
    Text {
        x: 720 - 60 - 230
        y: 260
        width: 230
        horizontalAlignment: Text.AlignHCenter
        text: "Talk to your Discord friends\nthe classic way."
        color: "white"
        font.family: Theme.helveticaNeue
        font.pixelSize: 14
    }
}
