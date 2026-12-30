// Contacts as a list: Skype's table (ContactsTableView, reference/vm/fake/contacts-list.png):
// a 17-point header, rows of 40 with a hairline under each that go on to the bottom. The
// columns: Name, the star (Favorites), Status (presence, and the mood or the status), Lists.
// Skype's fifth, Location, is left out: Discord knows none. A click on a header sorts by it.

import QtQuick
import QtQuick.Controls.Basic

Item {
    id: table

    required property var store
    property var people: []
    property var statusText: person => ""
    signal chosen(var person)
    signal menuAsked(var person, var item, real x, real y)

    // --- the order
    readonly property string column: store.prefs.contactsSort.replace("-", "")
    readonly property bool backwards: store.prefs.contactsSort.startsWith("-")
    function sortBy(id) { store.prefs.contactsSort = id === column && !backwards ? "-" + id : id }
    function listsOf(person) { return store.lists.filter(l => l.members.includes(person.id)).map(l => l.name).join(", ") }
    // the star is the conversation's: a contact never written to has none to put one on
    function starred(person) { const channel = store.directWith(person.id); return channel !== "" && store.isFavorite(channel) }
    readonly property var rows: {
        const rank = { online: 0, idle: 1, dnd: 2 }
        const key = { star: p => starred(p) ? 0 : 1, status: p => rank[store.presenceOf(p.id)] ?? 3,
                      lists: p => listsOf(p) }[column]
        const way = backwards ? -1 : 1
        const byName = (a, b) => a.name.localeCompare(b.name)
        return people.slice().sort((a, b) => {
            if (!key) return way * byName(a, b)
            const [first, second] = [key(a), key(b)]
            if (first === second) return byName(a, b)
            // (whoever is in no list comes last)
            if (first === "" || second === "") return way * (first === "" ? 1 : -1)
            return way * (column === "lists" ? first.localeCompare(second) : first - second)
        })
    }

    // Skype's widths; a wider window shares the rest out
    readonly property int spare: Math.max(0, Math.floor((width - 683) / 3))
    readonly property int nameWidth: 203 + spare
    readonly property int statusX: nameWidth + 33
    readonly property int listsX: statusX + 203 + spare

    component Header: Rectangle {
        id: header
        property string column
        property string title
        readonly property bool chosen: table.column === column
        height: 17
        gradient: Gradient {
            GradientStop { position: 0; color: header.chosen ? "#d5dbe1" : "#f8f8f8" }
            GradientStop { position: 0.15; color: header.chosen ? "#d2d8df" : "#ebebeb" }
            GradientStop { position: 1; color: header.chosen ? "#c1c8d2" : "#dadada" }
        }
        Text {
            x: 8; width: parent.width - 24
            anchors.verticalCenter: parent.verticalCenter
            elide: Text.ElideRight
            text: header.title
            font.family: Theme.ui; font.pixelSize: 11
            color: "black"
        }
        // which way it's sorted
        Canvas {
            visible: header.chosen && header.width > 40
            x: parent.width - 11; y: 5
            width: 7; height: 6
            rotation: table.backwards ? 180 : 0
            onPaint: {
                const c = getContext("2d")
                c.fillStyle = "#7e93b6"
                c.beginPath(); c.moveTo(0, 6); c.lineTo(3.5, 0); c.lineTo(7, 6); c.closePath(); c.fill()
            }
        }
        Rectangle { visible: header.column !== "lists"; anchors.right: parent.right; width: 1; height: parent.height; color: "#b8b8b8" }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: "#b8b8b8" }
        MouseArea { objectName: "sort-" + header.column; anchors.fill: parent; onClicked: table.sortBy(header.column) }
    }
    Header { column: "name"; title: "Name"; width: table.nameWidth; Component.onCompleted: children[0].x = 12 }
    Header {
        column: "star"; x: table.nameWidth; width: 33
        Image { x: 12; y: 5; source: table.store.image("ContactsListColumnHeaderFavorite") }
    }
    Header { column: "status"; title: "Status"; x: table.statusX; width: table.listsX - x }
    Header { column: "lists"; title: "Lists"; x: table.listsX; width: table.width - x }

    ListView {
        id: list
        y: 17
        width: parent.width
        height: parent.height - y
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        model: table.rows
        // the lines go on below the last contact
        Column {
            z: -1
            y: list.contentHeight
            Repeater {
                model: Math.max(0, Math.ceil((list.height - list.contentHeight) / 40))
                Item {
                    width: list.width; height: 40
                    Rectangle { y: 39; width: parent.width; height: 1; color: "#efefef" }
                }
            }
        }
        delegate: Item {
            id: line
            required property var modelData
            readonly property string channel: table.store.directWith(modelData.id)
            readonly property string lists: table.listsOf(modelData)
            width: ListView.view.width
            height: 40
            Rectangle { y: 39; width: parent.width; height: 1; color: "#efefef" }
            MouseArea {
                anchors.fill: parent
                acceptedButtons: Qt.LeftButton | Qt.RightButton
                onClicked: mouse => mouse.button === Qt.RightButton ? table.menuAsked(line.modelData, line, mouse.x, mouse.y) : table.chosen(line.modelData)
            }
            Image {
                x: 12; y: 3
                width: 32; height: 32
                source: line.modelData.avatar || table.store.image("PictureContact46")
                sourceSize: Qt.size(64, 64)
                fillMode: Image.PreserveAspectCrop
            }
            Text {
                x: 57; width: table.nameWidth - x - 5
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: line.modelData.name
                font.family: Theme.ui; font.pixelSize: 12
                color: "black"
            }
            Image {
                visible: line.channel !== ""
                opacity: table.store.isFavorite(line.channel) ? 1 : 0.6
                x: table.nameWidth + 9; y: 13
                source: table.store.image(table.store.isFavorite(line.channel) ? "StarOn" : "StarOff")
                MouseArea { objectName: "star-" + line.modelData.id; anchors.fill: parent; anchors.margins: -5; onClicked: table.store.toggleFavorite(line.channel) }
            }
            Image {
                x: table.statusX + 15 - width / 2
                anchors.verticalCenter: parent.verticalCenter
                source: table.store.presenceImage(table.store.presenceOf(line.modelData.id))
            }
            Text {
                x: table.statusX + 30; width: table.listsX - x - 6
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: table.statusText(line.modelData).replace(/\s*\n\s*/g, " ")
                textFormat: Text.PlainText
                font.family: Theme.ui; font.pixelSize: 11
                color: "#7f7f7f"
            }
            Text {
                x: table.listsX + 8; width: table.width - x - 8
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                text: line.lists || "--"
                font.family: Theme.ui; font.pixelSize: 11
                color: "#7f7f7f"
            }
        }
    }
}
