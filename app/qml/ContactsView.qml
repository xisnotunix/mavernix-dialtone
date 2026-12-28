// Contacts, as Skype 6 showed them on the right (reference/10, 11, 18): a filter bar (Online,
// All; the chosen one in a grey capsule), Add Contact and the grid/list switch on its right,
// and the contacts as large picture tiles (ContactGridLargePrototypeView) or as rows.
// The contacts are Discord's friends; a tile opens the conversation with that friend.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: view

    required property var store
    property string filter: ""
    property string show: "all"      // "online", "all" or "list:N"
    readonly property var list: show.startsWith("list:") ? (store.lists[Number(show.slice(5))] ?? null) : null
    onListChanged: if (!list && show.startsWith("list:")) Qt.callLater(() => { if (!view.list) view.show = "all" })
    readonly property bool grid: store.prefs.contactsGrid

    color: "white"
    readonly property string uiFont: Theme.ui

    readonly property var people: {
        const wanted = filter.toLowerCase()
        const echo = list ? [] : wanted === "" || store.echo.name.toLowerCase().includes(wanted) ? [store.echo] : []
        return echo.concat(store.friends
            .filter(f => wanted === "" || f.name.toLowerCase().includes(wanted) || (f.username ?? "").toLowerCase().includes(wanted))
            .filter(f => list ? list.members.includes(f.id) : show !== "online" || store.presenceOf(f.id) !== "offline")
            .slice().sort((a, b) => a.name.localeCompare(b.name)))
    }
    function statusText(friend) {
        if (friend.id === store.echoId) return "Sound test service"
        const mood = store.moods[friend.id]
        if (mood) return mood
        return { online: "Online", idle: "Away", dnd: "Do Not Disturb" }[store.presence[friend.id]] ?? "Offline"
    }
    Connections {
        target: view.store
        function onAddContactAsked() { addContact.open() }
    }
    function openWith(friend) {
        store.messagePerson(friend.id)
    }
    // a contact's menu, and the lists they can be put in
    function contactMenu(friend, item, x, y) {
        menu.entries = store.personEntries(friend).concat(friend.id === store.echoId ? [] : ["-",
            { text: "Add to List…", action: () => listMenu.openFor(friend, item, x, y) }])
        menu.popupAt(item, x, y)
    }
    MacMenu { id: menu; parent: view; width: 180 }
    MacMenu {
        id: listMenu
        parent: view
        width: 200
        function openFor(friend, item, x, y) {
            entries = view.store.lists.map((l, i) => ({ text: l.name, checked: l.members.includes(friend.id), action: () => view.store.toggleInList(i, friend.id) }))
                .concat(view.store.lists.length ? ["-"] : [])
                .concat([{ text: "New List…", action: () => view.newList([friend.id]) }])
            popupAt(item, x, y)
        }
    }
    function newList(members) {
        sheet.ask("Enter list name:", "Untitled List", "OK", name => { store.addList(name, members); show = "list:" + (store.lists.length - 1) })
    }
    function listEntries(index) {
        const name = store.lists[index].name
        return [
            { text: "Rename…", action: () => sheet.ask("Rename “" + name + "”:", name, "Rename", text => store.renameList(index, text)) },
            { text: "Delete…", action: () => sheet.confirm("Are you sure you want to delete the list “" + name + "”?",
                store.lists[index].members.length ? "Deleting this list will not delete any of its contacts." : "This will permanently delete the list from your contacts.",
                "Delete", () => { show = "all"; store.removeList(index) }) }
        ]
    }
    MacSheet { id: sheet; parent: view; store: view.store }

    // --- the filter bar
    // ContactGroupHeaderView (reference/vm/fake): 49 high, a light grey gradient over a #ccc line
    Rectangle {
        id: filters
        width: parent.width
        height: 49
        gradient: Gradient {
            GradientStop { position: 0; color: "#f7f7f7" }
            GradientStop { position: 1; color: "#f1f1f1" }
        }
        Row {
            id: bar
            x: 14
            anchors.verticalCenter: parent.verticalCenter
            spacing: 4
            readonly property var all: [{ id: "online", title: "Online" }, { id: "all", title: "All" }]
                .concat(view.store.lists.map((l, i) => ({ id: "list:" + i, title: l.name })))
            // as many as fit before Add Contact; the rest under "more lists"
            FontMetrics { id: measure; font.family: view.uiFont; font.pixelSize: 12; font.bold: true }
            readonly property int fit: {
                let used = 0
                const room = view.width - 14 - 210 - 34
                for (let i = 0; i < all.length; i++) {
                    used += Math.ceil(measure.advanceWidth(all[i].title)) + 24
                    if (used > room) return Math.max(2, i)
                }
                return all.length
            }
            Repeater {
                model: bar.all.slice(0, bar.fit)
                Rectangle {
                    required property var modelData
                    readonly property bool chosen: view.show === modelData.id
                    width: label.implicitWidth + 18
                    height: 18
                    radius: 9
                    // the chosen one in a grey capsule (a gradient's stops can't see `chosen`)
                    color: chosen ? "#8b8b8b" : "transparent"
                    Text {
                        id: label
                        anchors.centerIn: parent
                        text: modelData.title
                        font.family: view.uiFont; font.pixelSize: 12; font.bold: true
                        color: parent.chosen ? "white" : "#333"
                    }
                    MouseArea {
                        anchors.fill: parent
                        acceptedButtons: Qt.LeftButton | Qt.RightButton
                        onClicked: mouse => {
                            if (mouse.button === Qt.LeftButton) { view.show = modelData.id; return }
                            if (!modelData.id.startsWith("list:")) return
                            menu.entries = view.listEntries(Number(modelData.id.slice(5)))
                            menu.popupAt(parent, 0, parent.height + 4)
                        }
                    }
                }
            }
            // the lists that don't fit
            Text {
                id: more
                visible: bar.fit < bar.all.length
                height: 18
                leftPadding: 4; rightPadding: 4
                verticalAlignment: Text.AlignVCenter
                text: "»"
                font.family: view.uiFont; font.pixelSize: 15
                color: "#333"
                MouseArea {
                    anchors.fill: parent
                    onClicked: {
                        listMenu.entries = bar.all.slice(bar.fit).map(l => ({ text: l.title, checked: view.show === l.id, action: () => view.show = l.id }))
                        listMenu.popupAt(more, 0, more.height + 4)
                    }
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.rightMargin: 8
            y: 13
            spacing: 10
            // Add Contact: a friend request by Discord username
            PillButton {
                id: addButton
                store: view.store
                label: "Add Contact"
                anchors.verticalCenter: parent.verticalCenter
                onClicked: addContact.open()
                Popup {
                    id: addContact
                    y: parent.height + 8
                    x: parent.width - width + 20
                    width: 260; height: 112
                    padding: 14
                    onOpened: { username.text = ""; view.store.actionProblem = ""; username.forceActiveFocus() }
                    background: Rectangle { radius: 4; color: "#f2f2f2"; border.color: "#a6a6a6" }
                    contentItem: Item {
                        Text { text: "Discord username:"; font.family: view.uiFont; font.pixelSize: 12; color: "#222" }
                        Rectangle {
                            y: 20; width: parent.width; height: 22
                            color: "white"; border.color: username.activeFocus ? "#7aa2d6" : "#a9a9a9"
                            TextInput {
                                id: username
                                anchors.fill: parent; anchors.leftMargin: 5; anchors.rightMargin: 5
                                verticalAlignment: TextInput.AlignVCenter
                                font.family: view.uiFont; font.pixelSize: 12
                                clip: true
                                Keys.onReturnPressed: sendRequest.clicked()
                            }
                        }
                        Text {
                            y: 48; width: parent.width - 120
                            elide: Text.ElideRight
                            text: view.store.actionProblem
                            font.family: view.uiFont; font.pixelSize: 10; color: "#c0392b"
                        }
                        Row {
                            anchors.right: parent.right; anchors.bottom: parent.bottom
                            spacing: 6
                            PillButton { store: view.store; label: "Cancel"; onClicked: addContact.close() }
                            PillButton {
                                id: sendRequest
                                store: view.store; label: "Add"
                                active: username.text.trim() !== ""
                                onClicked: { view.store.addFriend(username.text.trim()); addContact.close() }
                            }
                        }
                    }
                }
            }
            // grid or list: one rounded capsule of two halves, the chosen one pressed in
            // (reference/33; colours from reference/vm/fake)
            Rectangle {
                width: 59; height: 22
                radius: 11
                border.color: "#959595"
                clip: true
                gradient: Gradient {
                    GradientStop { position: 0; color: "#eeeeee" }
                    GradientStop { position: 0.12; color: "#e3e3e3" }
                    GradientStop { position: 0.85; color: "#d1d1d1" }
                    GradientStop { position: 1; color: "#c4c4c4" }
                }
                // the chosen half: darker, shaded at the top
                property Gradient pressed: Gradient {
                    GradientStop { position: 0; color: "#929292" }
                    GradientStop { position: 0.12; color: "#a8a8a8" }
                    GradientStop { position: 0.3; color: "#bcbcbc" }
                    GradientStop { position: 0.45; color: "#c4c4c4" }
                    GradientStop { position: 1; color: "#b9b9b9" }
                }
                Rectangle {
                    id: chosenHalf
                    x: view.grid ? 1 : parent.width / 2
                    y: 1
                    width: parent.width / 2 - 1; height: parent.height - 2
                    radius: 10
                    gradient: parent.pressed
                    // square off the inner edge
                    Rectangle {
                        x: view.grid ? parent.width - 10 : 0; width: 10; height: parent.height
                        gradient: chosenHalf.parent.pressed
                    }
                }
                Rectangle { anchors.horizontalCenter: parent.horizontalCenter; width: 1; height: parent.height; color: "#9c9c9c" }
                Image { x: parent.width / 4 - width / 2; anchors.verticalCenter: parent.verticalCenter; source: view.store.image("ContactsViewLarge") }
                Image { x: parent.width * 3 / 4 - width / 2; anchors.verticalCenter: parent.verticalCenter; source: view.store.image("ContactsViewSmall") }
                MouseArea { width: parent.width / 2; height: parent.height; onClicked: view.store.prefs.contactsGrid = true }
                MouseArea { x: parent.width / 2; width: parent.width / 2; height: parent.height; onClicked: view.store.prefs.contactsGrid = false }
            }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#cccccc" }
    }

    // --- contact requests: theirs to accept or decline, yours waiting
    Column {
        id: requestList
        y: filters.height
        width: parent.width
        visible: view.store.requests.length > 0
        Repeater {
            model: view.store.requests
            Rectangle {
                required property var modelData
                width: requestList.width
                height: 46
                color: "#f4f8fc"
                Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#dfe6ee" }
                Rectangle {
                    x: 14; anchors.verticalCenter: parent.verticalCenter
                    width: 32; height: 32; border.color: "#c8c8c8"
                    Image { anchors.fill: parent; anchors.margins: 1; fillMode: Image.PreserveAspectCrop
                            source: modelData.user.avatar || view.store.image("PictureContact46") }
                }
                Text {
                    x: 56; y: 8
                    text: modelData.user.name
                    font.family: view.uiFont; font.pixelSize: 12; font.bold: true; color: "#222"
                }
                Text {
                    x: 56; y: 25
                    text: modelData.incoming ? "would like to add you as a contact" : "Contact request sent"
                    font.family: view.uiFont; font.pixelSize: 11; color: "#7a7a7a"
                }
                Row {
                    anchors.right: parent.right; anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: 6
                    PillButton {
                        store: view.store
                        label: modelData.incoming ? "Decline" : "Cancel Request"
                        onClicked: view.store.answerRequest(modelData.user.id, false)
                    }
                    PillButton {
                        visible: modelData.incoming
                        store: view.store
                        label: "Accept"
                        onClicked: view.store.answerRequest(modelData.user.id, true)
                    }
                }
            }
        }
    }

    // --- the tiles
    GridView {
        id: tiles
        visible: view.grid
        y: filters.height + (requestList.visible ? requestList.height : 0)
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        // ContactsCollectionView: items 206 x 218 spread evenly over the width, rows 234 apart,
        // the picture 164 x 164 at the top of each (reference/vm/fake)
        readonly property int columns: Math.max(1, Math.floor(width / 206))
        topMargin: 18
        cellWidth: Math.floor(width / columns)
        cellHeight: 234
        model: view.people
        delegate: Item {
            id: tile
            required property var modelData
            width: tiles.cellWidth
            height: tiles.cellHeight
            Item {
                id: frame
                anchors.horizontalCenter: parent.horizontalCenter
                y: 7
                width: 164; height: 164
                Image {
                    anchors.fill: parent
                    source: tile.modelData.avatar ? tile.modelData.avatar.replace("size=128", "size=256") : view.store.image("PictureContact160")
                    fillMode: Image.PreserveAspectCrop
                }
                // presence in the corner, on a white square (a 20 x 20 view 2 in from the corner)
                Rectangle {
                    anchors.right: parent.right; anchors.top: parent.top
                    anchors.margins: 2
                    width: 20; height: 20
                    radius: 2
                    color: "white"
                    Image { anchors.centerIn: parent; source: view.store.presenceImage(view.store.presenceOf(tile.modelData.id)) }
                }
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 184
                width: 169
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.modelData.name
                font.family: view.uiFont; font.pixelSize: 12; font.bold: true
                color: "black"
            }
            Text {
                anchors.horizontalCenter: parent.horizontalCenter
                y: 198
                width: 163
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: view.statusText(tile.modelData)
                font.family: view.uiFont; font.pixelSize: 11
                color: "#929292"
            }
            MouseArea {
                anchors.fill: frame
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? view.contactMenu(tile.modelData, frame, mouse.x, mouse.y) : view.openWith(tile.modelData)
            }
        }
    }

    // --- as rows
    ListView {
        visible: !view.grid
        y: filters.height + (requestList.visible ? requestList.height : 0)
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: view.people
        delegate: Rectangle {
            id: line
            required property var modelData
            required property int index
            width: ListView.view.width
            height: 52
            color: index % 2 ? "#f5f7fa" : "white"
            Rectangle {
                id: small
                x: 14; anchors.verticalCenter: parent.verticalCenter
                width: 38; height: 38
                border.color: "#c8c8c8"
                Image { anchors.fill: parent; anchors.margins: 1; source: line.modelData.avatar || view.store.image("PictureContact46"); fillMode: Image.PreserveAspectCrop }
            }
            Image { x: 62; anchors.verticalCenter: parent.verticalCenter; source: view.store.presenceImage(view.store.presenceOf(line.modelData.id)) }
            Text {
                x: 82; y: 10
                text: line.modelData.name
                font.family: view.uiFont; font.pixelSize: 12; font.bold: true; color: "#222"
            }
            Text {
                x: 82; y: 27
                width: parent.width - 100
                elide: Text.ElideRight
                text: view.statusText(line.modelData)
                font.family: view.uiFont; font.pixelSize: 11; color: "#8a8a8a"
            }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? view.contactMenu(line.modelData, line, mouse.x, mouse.y) : view.openWith(line.modelData)
            }
        }
    }
}
