// The call alone on the whole screen: the same stage, its buttons along the bottom.
// Esc or the button leaves it; the call ending closes it.

import QtQuick
import QtQuick.Window

Window {
    id: window
    required property var store
    title: (store.appName + " Call")
    color: "black"
    visibility: store.callFullscreen && store.activeCall ? Window.FullScreen : Window.Hidden
    onClosing: store.callFullscreen = false

    CallView {
        anchors.fill: parent
        store: window.store
        fullscreen: true
        focus: true
        Keys.onEscapePressed: window.store.callFullscreen = false
    }
}
