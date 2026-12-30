// History (reference/27; measured on reference/vm/fake/history.png): the conversations by when
// they last had something, under TODAY, YESTERDAY, THIS WEEK, LAST WEEK and OLDER (26-point
// headers); each 46-point row the picture (32), the name, the date (the time for today and
// yesterday, the day this week and last, "Dec 1, 2026" before) and, in grey, what happened
// last: the last message in quotes, "Call, 12:47", "Sent a file: photos.zip", in a group after
// its author's first name. Opening the page loads the last messages of the conversations not
// yet read.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: history

    required property var store
    color: "white"
    readonly property string uiFont: Theme.ui

    // the conversations whose last message isn't known yet get theirs (a few at a time)
    onVisibleChanged: if (visible) {
        let asked = 0
        for (const conversation of store.conversations) {
            if (asked >= 15) break
            if (!(conversation.id in store.messages) && conversation.last_time) {
                core.send({ cmd: "history", channel: conversation.id })
                asked++
            }
        }
    }

    // the start of today and of this week (the locale's first day)
    function today() { const day = new Date(); day.setHours(0, 0, 0, 0); return day }
    function weekStart() {
        const day = today()
        const back = (day.getDay() - Qt.locale().firstDayOfWeek % 7 + 7) % 7
        day.setDate(day.getDate() - back)
        return day.getTime()
    }
    function section(ms) {
        const start = today().getTime()
        const week = weekStart()
        if (ms >= start) return "TODAY"
        if (ms >= start - 86400000) return "YESTERDAY"
        if (ms >= week) return "THIS WEEK"
        if (ms >= week - 7 * 86400000) return "LAST WEEK"
        return "OLDER"
    }
    function dateText(ms) {
        const date = new Date(ms)
        const start = today().getTime()
        if (ms >= start - 86400000) return Qt.locale().toString(date, Qt.locale().timeFormat(Locale.ShortFormat))
        if (ms >= weekStart() - 7 * 86400000) return Qt.locale().dayName(date.getDay(), Locale.LongFormat)
        return Qt.locale().toString(date, "MMM d, yyyy")
    }
    function clock(seconds) {
        const two = n => (n < 10 ? "0" : "") + n
        return (seconds >= 3600 ? Math.floor(seconds / 3600) + ":" + two(Math.floor(seconds / 60) % 60) : Math.floor(seconds / 60)) + ":" + two(seconds % 60)
    }
    function lastEvent(conversation) {
        store.messagesRevision
        const list = store.messages[conversation.id] ?? []
        const last = list[list.length - 1]
        if (!last) return ""
        if (last.localKind === "callEnded") return "Call, " + clock(last.seconds ?? 0)
        if (last.kind === 3) return "Call"
        const files = last.attachments ?? []
        const what = last.text ? "“" + store.wordsOf(last.text).replace(/\s+/g, " ").slice(0, 80) + "”"
                   : files.length ? "Sent a file: " + files[0].filename
                   : ""
        // in a group, who wrote it
        if (what && conversation.kind !== "direct" && last.author && last.author.id !== store.me?.id)
            return (last.author.name ?? "").split(" ")[0] + ": " + what
        return what
    }

    readonly property var rows: {
        const rows = []
        let current = ""
        for (const conversation of store.conversations.filter(c => c.last_time)) {
            const name = section(conversation.last_time)
            if (name !== current) {
                rows.push({ header: name })
                current = name
            }
            rows.push({ conversation: conversation })
        }
        return rows
    }

    ListView {
        anchors.fill: parent
        clip: true
        model: history.rows
        boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: ScrollBar {}
        delegate: Item {
            id: row
            required property var modelData
            width: ListView.view.width
            height: modelData.header ? 26 : 46

            Text {
                visible: !!row.modelData.header
                x: 12; y: 10
                text: row.modelData.header ?? ""
                font.family: history.uiFont; font.pixelSize: 11
                color: "#929292"
            }

            Item {
                visible: !row.modelData.header
                anchors.fill: parent
                readonly property var conversation: row.modelData.conversation ?? null
                // the columns (the nib's table): name 246, date 85, what happened the rest
                Image {
                    x: 12; y: 7
                    width: 32; height: 32
                    source: (parent.conversation?.kind === "direct" ? parent.conversation.recipients[0]?.avatar
                             : parent.conversation?.kind === "channel" ? parent.conversation.server?.icon : "")
                            || history.store.image(parent.conversation?.kind === "direct" ? "PictureContact46" : "PictureConference46")
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: 64
                }
                Text {
                    x: 58; y: 15
                    width: 246 - x
                    elide: Text.ElideRight
                    text: history.store.title(parent.conversation)
                    font.family: history.uiFont; font.pixelSize: 12
                    color: "black"
                }
                Text {
                    x: 250; y: 16
                    width: 85
                    elide: Text.ElideRight
                    text: parent.conversation ? history.dateText(parent.conversation.last_time) : ""
                    font.family: history.uiFont; font.pixelSize: 11
                    color: "#929292"
                }
                Text {
                    x: 338; y: 16
                    width: history.width - x - 14
                    elide: Text.ElideRight
                    text: parent.conversation ? history.lastEvent(parent.conversation) : ""
                    font.family: history.uiFont; font.pixelSize: 11
                    color: "#929292"
                }
                MouseArea {
                    anchors.fill: parent
                    onClicked: history.store.open(parent.conversation.id)
                }
            }
        }
    }
}
