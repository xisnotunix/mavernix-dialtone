// The conversation: Skype 6's chat style (Panamericana, chat-style/css/main.css) drawn with
// Qt Quick, with no web page. The numbers below are that stylesheet's. Only the rows in sight
// exist, and a change touches its own row, so memory stays level however long it runs.
// In a message: Skype's emoticons for its shortcuts and for Unicode emoji, Discord's mentions
// as names, the message answered quoted above, pictures, link previews, reactions; files as
// Skype's file transfers. Dragging selects across messages. A right click opens the menu.

import QtQuick
import QtQuick.Controls.Basic

Rectangle {
    id: chat

    required property var store
    property string channel: ""
    signal messageMenu(var message, string selection, string link, point at)

    // a run of messages from one sender within this long reads as one, as Skype grouped them
    readonly property int followupMs: 5 * 60 * 1000
    readonly property string bodyFont: Theme.helveticaNeue
    readonly property string headFont: Theme.ui
    readonly property var place: store.serverChannels[channel] ?? null

    color: "white"
    clip: true

    function escapeHtml(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
    }
    function nameOf(user) {
        const person = store.person(user)
        return person && person.name ? person.name : "someone"
    }
    function channelName(id) {
        const where = store.serverChannels[id]
        return where ? where.channel.name : "channel"
    }
    readonly property var tokens: new RegExp("(https?://[^\\s<]+)|<(@!?|#|@&)(\\d+)>|<(a?):(\\w+):(\\d+)>|("
        + store.emoticonPattern.source + ")", "g")
    readonly property var frameCounts: {
        // emoticon -> [frames, ms], from the stylesheet the emoticon pictures were made with
        const found = {}
        const each = /\.emo-([\w-]+) \{[^}]*--n:(\d+); --t:([\d.]+)s/g
        const css = core.readText("chat-style/emoticons.css")
        let m
        while ((m = each.exec(css)) !== null) found[m[1]] = [Number(m[2]), Number(m[3]) * 1000]
        return found
    }
    // the words as Qt's rich text; an emoticon is an empty 20x20 picture there, and the moving
    // one is laid over it. {html, pictures: [{id} or {url}] in order, copy: what each place in
    // the shown text gives when copied (an emoticon its shortcut)}
    function rich(raw, edited, size, line) {
        const text = raw ?? ""
        const pictures = [], copy = []
        const hole = '<img src="' + projectUrl + 'app/qml/empty.png" width="20" height="20" align="bottom">'
        let html = "", at = 0, found
        const plain = said => { html += escapeHtml(said).replace(/\n/g, "<br>"); for (let i = 0; i < said.length; i++) copy.push(said[i]) }
        tokens.lastIndex = 0
        while ((found = tokens.exec(text)) !== null) {
            if (found[0] === "") { tokens.lastIndex++; continue }
            plain(text.slice(at, found.index))
            at = found.index + found[0].length
            if (found[1]) {
                html += '<a href="' + escapeHtml(found[1]) + '">'; plain(found[1]); html += '</a>'
            } else if (found[2]) {
                const kind = found[2], id = found[3]
                const label = kind === "#" ? "#" + channelName(id) : kind === "@&" ? "@role" : "@" + nameOf(id)
                const mine = store.me && id === store.me.id
                html += '<span style="background-color:' + (mine ? "rgba(0,175,240,0.35)" : "rgba(0,175,240,0.15)") + '">'; plain(label); html += '</span>'
            } else if (found[5]) {
                pictures.push({ url: "https://cdn.discordapp.com/emojis/" + found[6] + (found[4] ? ".gif" : ".png") + "?size=40", moving: !!found[4] })
                html += hole; copy.push(":" + found[5] + ":")
            } else if (store.prefs.showEmoticons) {
                pictures.push({ id: store.emoticonLookup[found[7]] })
                html += hole; copy.push(found[7])
            } else plain(found[7])
        }
        plain(text.slice(at))
        if (edited) html += '<span style="color:#999;font-size:10px"> (edited)</span>'
        return { pictures: pictures, copy: copy, empty: text === "" && !edited,
                 html: '<style>a{color:#007ec4;text-decoration:none} p{white-space:pre-wrap;margin:0}</style><p style="line-height:' + (line ?? 20) + 'px">' + html + '</p>' }
    }

    function sizeText(bytes) {
        if (!bytes) return ""
        if (bytes < 1024) return bytes + " bytes"
        if (bytes < 1024 * 1024) return Math.round(bytes / 1024) + " KB"
        return (bytes / 1024 / 1024).toFixed(1) + " MB"
    }
    function fileIcon(attachment) {
        const type = attachment.type ?? "", name = (attachment.filename ?? "").toLowerCase()
        const kind = type.startsWith("image/") ? "image" : type.startsWith("audio/") ? "audio"
            : type.startsWith("video/") ? "video" : type === "application/pdf" ? "pdf"
            : /\.(zip|rar|7z|tar|gz|xz|zst)$/.test(name) ? "archive" : "file"
        return projectUrl + "chat-style/filetypes/" + kind + ".png"
    }
    function duration(seconds) {
        if (seconds < 60) return seconds === 1 ? "1 second" : seconds + " seconds"
        const minutes = Math.floor(seconds / 60), rest = seconds % 60
        return (minutes === 1 ? "1 minute" : minutes + " minutes") + (rest ? " " + (rest === 1 ? "1 second" : rest + " seconds") : "")
    }
    function isPicture(a) { return (a.type ?? "").startsWith("image/") && !!a.url }
    // a picture's size here: its own, within the limits
    function fit(w, h, maxW, maxH) {
        if (!w || !h) return null
        const k = Math.min(1, maxW / w, maxH / h)
        return Qt.size(Math.round(w * k), Math.round(h * k))
    }
    // the pictures of a message: what was attached, and links that are only a picture
    function picturesOf(message) {
        const all = (message.attachments ?? []).filter(isPicture).map(a => ({ url: a.url, link: a.url,
            size: fit(a.width, a.height, 320, 240), moving: a.type === "image/gif" }))
        // stickers; the animated drawings Discord makes itself can't be shown, only named
        for (const s of message.stickers ?? [])
            if (s.url) all.push({ url: s.url, link: "", size: Qt.size(160, 160), moving: s.format === 4 })
        for (const e of message.embeds ?? [])
            if ((e.kind === "image" || e.kind === "gifv") && e.image)
                all.push({ url: e.image, link: e.url ?? e.image, size: fit(e.width, e.height, 320, 240), moving: /\.gif(\?|$)/.test(e.image) })
        return all
    }
    function cardsOf(message) {
        return (message.embeds ?? []).filter(e => (e.title || e.description || e.image) && !((e.kind === "image" || e.kind === "gifv") && e.image))
    }
    function openLink(link) {
        if (!link || link === "#") return
        // a Discord invite opens here, as a server to join
        const invite = link.match(/^https?:\/\/(?:www\.)?(?:discord\.gg|discord(?:app)?\.com\/invite)\/([A-Za-z0-9-]+)/)
        if (invite) { store.lookAtInvite(invite[1]); store.inviteAsked() }
        else if (/^(https?|mailto):/i.test(link)) Qt.openUrlExternally(link)
    }

    function roleColor(message) {
        if (!store.prefs.roleColors || !place) return ""
        const theirs = message.author_roles ?? []
        const role = (place.server.roles ?? []).find(r => theirs.includes(r[0]))
        return role ? role[1] : ""
    }

    // --- the rows: one per message, kept in step with the store without starting over
    ListModel { id: rows }
    // message id -> message; changed in place: a row reads its message again when its rev moves
    readonly property var byId: ({})
    function sync(changed) {
        const list = channel !== "" ? (store.messages[channel] ?? []) : []
        for (const key in byId) delete byId[key]
        for (const m of list) byId[m.id] = m
        const line = m => m.system || m.kind === 3 || m.localKind === "callEnded"
        const wordless = m => !(m.text || (m.attachments ?? []).some(isPicture)) && (m.attachments ?? []).length > 0
        const followed = i => i > 0 && !line(list[i]) && !line(list[i - 1]) && !wordless(list[i]) && list[i - 1].author.id === list[i].author.id
                              && list[i].time - list[i - 1].time < followupMs
        // the same at the start and at the end stays; what is between is replaced
        let head = 0
        while (head < list.length && head < rows.count && rows.get(head).mid === String(list[head].id)) head++
        let tail = 0
        while (tail < list.length - head && tail < rows.count - head
               && rows.get(rows.count - 1 - tail).mid === String(list[list.length - 1 - tail].id)) tail++
        if (rows.count - head - tail > 0) rows.remove(head, rows.count - head - tail)
        const fresh = []
        for (let i = head; i < list.length - tail; i++) fresh.push({ mid: String(list[i].id), followup: followed(i), rev: 0 })
        if (fresh.length) rows.insert(head, fresh)
        for (let i = 0; i < list.length; i++) {
            if (rows.get(i).followup !== followed(i)) rows.setProperty(i, "followup", followed(i))
            if (changed !== undefined && (changed === "" || String(list[i].id) === String(changed))) rows.setProperty(i, "rev", rows.get(i).rev + 1)
        }
        if (selection && (!byId[selection.from.mid] || !byId[selection.to.mid])) selection = null
    }

    // --- selecting: from a place in one message to a place in another ({mid, at} each)
    property var selection: null
    function rowOf(mid) { for (let i = 0; i < rows.count; i++) if (rows.get(i).mid === mid) return i; return -1 }
    // in order, as {first, start, last, end} by row
    readonly property var chosen: {
        if (!selection) return null
        const a = rowOf(selection.from.mid), b = rowOf(selection.to.mid)
        if (a < 0 || b < 0 || (a === b && selection.from.at === selection.to.at)) return null
        const forward = a < b || (a === b && selection.from.at <= selection.to.at)
        const low = forward ? selection.from : selection.to, high = forward ? selection.to : selection.from
        return { first: Math.min(a, b), start: low.at, last: Math.max(a, b), end: high.at }
    }
    function wordsOf(message) { return rich(message.system || message.text, false).copy }
    function selectedText() {
        if (!chosen) return ""
        if (chosen.first === chosen.last) return wordsOf(byId[rows.get(chosen.first).mid]).slice(chosen.start, chosen.end).join("")
        const lines = []
        for (let i = chosen.first; i <= chosen.last; i++) {
            const m = byId[rows.get(i).mid], all = wordsOf(m)
            const said = all.slice(i === chosen.first ? chosen.start : 0, i === chosen.last ? chosen.end : all.length).join("")
                || (i > chosen.first && i < chosen.last ? (m.attachments ?? []).map(a => a.filename).join(", ") : "")
            if (said !== "") lines.push("[" + Qt.formatTime(new Date(m.time), "HH:mm") + "] " + (m.system ? "" : (m.author_nick || m.author.name) + ": ") + said)
        }
        return lines.join("\n")
    }
    // (also what the menu bar's Edit menu calls)
    function copy() { const said = selectedText(); if (said !== "") core.copy(said) }
    function selectAll() {
        if (!rows.count) return
        const last = rows.get(rows.count - 1).mid
        selection = { from: { mid: rows.get(0).mid, at: 0 }, to: { mid: last, at: wordsOf(byId[last]).length } }
    }
    Keys.onPressed: event => {
        if (event.matches(StandardKey.Copy)) { copy(); event.accepted = true }
        else if (event.matches(StandardKey.SelectAll)) { selectAll(); event.accepted = true }
    }

    function toEnd() { view.positionViewAtEnd(); Qt.callLater(view.positionViewAtEnd) }
    onChannelChanged: { selection = null; rows.clear(); sync(); lookTyping(); view.following = true; toEnd() }

    // the pointer over the words: links, selecting, the menu (under the rows' own buttons)
    MouseArea {
        id: pointer
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        property string link: ""
        property bool dragging: false
        cursorShape: link !== "" ? Qt.PointingHandCursor : overWords ? Qt.IBeamCursor : Qt.ArrowCursor
        property bool overWords: false
        function rowAt(x, y) { return view.itemAt(10, Math.max(0, Math.min(view.height - 1, y)) + view.contentY) }
        // the place in the text nearest to a point
        function placeAt(x, y) {
            const row = rowAt(x, y) ?? (rows.count ? view.itemAtIndex(rows.count - 1) : null)
            if (!row) return null
            const at = row.words.mapFromItem(pointer, x, y)
            return { mid: row.mid, at: at.y < 0 ? 0 : at.y > row.words.height ? row.words.length : row.words.positionAt(at.x, at.y), row: row }
        }
        function look(x, y) {
            const row = rowAt(x, y)
            const at = row ? row.words.mapFromItem(pointer, x, y) : null
            overWords = !!at && row.words.visible && at.x >= 0 && at.y >= 0 && at.x < row.words.width && at.y < row.words.height
            link = overWords ? row.words.linkAt(at.x, at.y) : ""
        }
        onPressed: mouse => {
            chat.forceActiveFocus()
            look(mouse.x, mouse.y)
            if (mouse.button === Qt.RightButton) {
                const row = rowAt(mouse.x, mouse.y)
                chat.messageMenu(row ? row.message : null, chat.selectedText(), link, Qt.point(mouse.x, mouse.y))
                return
            }
            const place = placeAt(mouse.x, mouse.y)
            dragging = false
            chat.selection = place ? { from: { mid: place.mid, at: place.at }, to: { mid: place.mid, at: place.at } } : null
        }
        function drag(x, y) {
            const place = placeAt(x, y)
            if (place && chat.selection) chat.selection = { from: chat.selection.from, to: { mid: place.mid, at: place.at } }
            if (chat.chosen) dragging = true
        }
        onPositionChanged: mouse => {
            if (mouse.buttons & Qt.LeftButton) drag(mouse.x, mouse.y)
            else look(mouse.x, mouse.y)
        }
        onReleased: mouse => { if (mouse.button === Qt.LeftButton && !dragging && link !== "") chat.openLink(link) }
        // a double click takes the word
        onDoubleClicked: mouse => {
            const place = placeAt(mouse.x, mouse.y)
            if (!place || mouse.button !== Qt.LeftButton) return
            const all = chat.wordsOf(chat.byId[place.mid]), inWord = c => c !== undefined && /[^\s.,;:!?()"']/.test(c)
            let a = place.at, b = place.at
            while (a > 0 && inWord(all[a - 1])) a--
            while (b < all.length && inWord(all[b])) b++
            chat.selection = { from: { mid: place.mid, at: a }, to: { mid: place.mid, at: b } }
            dragging = true
        }
        // held past the edge, the chat goes on under the pointer
        Timer {
            interval: 30; repeat: true
            running: pointer.pressed && pointer.dragging && (pointer.mouseY < 0 || pointer.mouseY > pointer.height)
            onTriggered: {
                const by = pointer.mouseY < 0 ? Math.max(-30, pointer.mouseY / 2) : Math.min(30, (pointer.mouseY - pointer.height) / 2)
                view.following = false
                view.contentY = Math.max(view.originY, Math.min(view.originY + Math.max(0, view.contentHeight - view.height), view.contentY + by))
                pointer.drag(pointer.mouseX, pointer.mouseY)
            }
        }
    }

    // small parts the rows are made of
    component Head: Text {
        font.family: chat.headFont; font.pixelSize: 11
        color: "#4d000000"
    }
    component Dots: Row {
        height: 1; spacing: 1; clip: true
        Repeater { model: Math.ceil(parent.width / 2); Rectangle { width: 1; height: 1; color: "#dadada" } }
    }
    component Face: Image {
        property var person
        width: 32; height: 32
        sourceSize: Qt.size(64, 64)
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        source: (person && person.avatar) || chat.store.image("PictureContact46")
    }
    // words with their emoticons moving over them
    component Words: TextEdit {
        id: words
        property var said: ({ html: "", pictures: [] })
        enabled: false      // the pointer is handled for the whole chat at once
        readOnly: true
        wrapMode: TextEdit.Wrap
        textFormat: TextEdit.RichText
        text: said.html
        font.family: chat.bodyFont; font.pixelSize: 13
        color: "#1e1e1e"
        selectionColor: "#b5d5ff"; selectedTextColor: "#1e1e1e"
        persistentSelection: true
        // where the empty pictures came to stand
        readonly property var holes: {
            width; contentHeight; text
            if (!said.pictures.length) return []
            const plain = getText(0, length), found = []
            for (let i = 0; i < plain.length; i++)
                if (plain.charCodeAt(i) === 0xfffc) { const at = positionToRectangle(i); found.push(Qt.point(at.x, at.y + at.height - 18)) }
            return found
        }
        // a line with emoticons is a point higher here than in a browser
        readonly property int extra: new Set(holes.map(p => Math.round(p.y))).size
        Repeater {
            model: words.said.pictures.length
            Emoticon {
                required property int index
                picture: words.said.pictures[index]
                x: words.holes[index]?.x ?? 0; y: words.holes[index]?.y ?? 0
            }
        }
    }
    // one emoticon: Skype's strip of frames, or a server's own picture
    component Emoticon: Item {
        id: spot
        property var picture: null
        readonly property var frames: picture?.id ? (chat.frameCounts[picture.id] ?? [1, 1000]) : null
        readonly property bool playing: chat.visible && chat.store.prefs.animateEmoticons
        width: 20; height: 20
        clip: true
        Image {
            property int frame: 0
            visible: !!spot.frames
            y: -20 * Math.min(frame, spot.frames ? spot.frames[0] - 1 : 0)
            width: 20; height: spot.frames ? 20 * spot.frames[0] : 20
            asynchronous: true
            source: spot.frames ? projectUrl + "chat-style/emoticons/" + spot.picture.id + ".png" : ""
            NumberAnimation on frame {
                running: !!spot.frames && spot.playing
                from: 0; to: spot.frames ? spot.frames[0] : 0
                duration: spot.frames ? spot.frames[1] : 1000
                loops: Animation.Infinite
            }
        }
        Loader {
            anchors.fill: parent
            active: !spot.frames && !!spot.picture?.url
            sourceComponent: Picture { url: spot.picture.url; moving: spot.picture.moving ?? false }
        }
    }
    // a picture from the net; a GIF moves
    component Picture: Item {
        id: picture
        property string url: ""
        property bool moving: false
        readonly property size natural: still.visible ? Qt.size(still.implicitWidth, still.implicitHeight) : Qt.size(gif.implicitWidth, gif.implicitHeight)
        Image {
            id: still
            anchors.fill: parent
            visible: !picture.moving
            source: picture.moving ? "" : picture.url
            // (no larger in memory than it is drawn, on a 2x screen too)
            sourceSize: Qt.size(640, 480)
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true; cache: false
        }
        AnimatedImage {
            id: gif
            anchors.fill: parent
            visible: picture.moving
            source: picture.moving ? picture.url : ""
            fillMode: Image.PreserveAspectFit
            horizontalAlignment: Image.AlignLeft
            asynchronous: true; cache: false
            playing: chat.visible
        }
    }

    ListView {
        id: view
        anchors.fill: parent
        model: rows
        boundsBehavior: Flickable.StopAtBounds
        // the wheel scrolls; dragging selects
        acceptedButtons: Qt.NoButton
        cacheBuffer: 400
        // the chat stays at its end when it was there, however the rows' heights settle
        property bool following: true
        // (moved by the wheel or the scroll bar, not by rows settling)
        readonly property bool byHand: moving || bar.pressed
        onContentYChanged: if (byHand) lookWhere()
        onMovementEnded: lookWhere()
        function lookWhere() {
            following = atYEnd || contentY + height > originY + contentHeight - 20
            if (contentY - originY < 60 && chat.channel !== "") chat.store.loadOlder(chat.channel)
        }
        onContentHeightChanged: if (following) Qt.callLater(positionViewAtEnd)
        onHeightChanged: if (following) Qt.callLater(positionViewAtEnd)
        ScrollBar.vertical: ScrollBar { id: bar }

        // "… is typing": its place is always kept, as in Skype
        footer: Item {
            width: view.width; height: 58
            readonly property bool shown: chat.typist !== ""
            Rectangle {
                visible: rows.count > 0 && (parent.shown || view.endsOwn)
                width: parent.width; height: 1; color: "#ececec"
            }
            AnimatedImage {
                visible: parent.shown; playing: visible
                x: 30; y: 20; width: 16; height: 16
                source: parent.shown ? projectUrl + "chat-style/gfx/typing-16x16-white.gif" : ""
            }
            Head { visible: parent.shown; x: 76; y: 20; font.bold: true; font.pixelSize: 12; text: chat.typist + " is typing…"; textFormat: Text.PlainText }
        }
        readonly property bool endsOwn: {
            const last = rows.count ? chat.byId[rows.get(rows.count - 1).mid] : null
            return !!last && !last.system && (last.kind === 3 || last.localKind === "callEnded" || (chat.store.me && last.author.id === chat.store.me.id)
                || ((last.attachments ?? []).some(a => !chat.isPicture(a))))
        }

        delegate: Item {
            id: row
            required property int index
            required property string mid
            required property bool followup
            required property int rev
            // (a new object each time, so that a change inside the message is seen)
            readonly property var message: { rev; const m = chat.byId[mid]; return m ? Object.assign({}, m) : ({ author: {}, text: "", time: 0 }) }
            readonly property bool own: !!chat.store.me && message.author.id === chat.store.me.id
            readonly property bool call: message.kind === 3 || message.localKind === "callEnded"
            readonly property bool alert: !call && !!message.system
            readonly property var files: call || alert ? [] : (message.attachments ?? []).filter(a => !chat.isPicture(a))
            readonly property var pictures: call || alert ? [] : chat.picturesOf(message)
            readonly property var cards: call || alert ? [] : chat.cardsOf(message)
            readonly property bool talk: !call && !alert && (!files.length || !!message.text || pictures.length > 0)
            readonly property bool named: !!chat.store.me && !own && talk
                && ((message.mentions ?? []).includes(chat.store.me.id) || !!message.mention_everyone)
            readonly property string clock: message.time ? Qt.formatTime(new Date(message.time), "HH:mm") : ""
            readonly property int line: index > 0 && !followup ? 1 : 0
            readonly property string person: message.author_nick || message.author.name || ""
            property alias words: body
            width: view.width
            height: call ? line + 41 : alert ? line + 59 : (talk ? talkPart.height : 0) + (files.length ? filePart.height : 0)

            // --- a call's start or end; Discord's own lines (joins, pins, renames): Skype's grey alert
            Rectangle { visible: (row.call || row.alert) && row.line === 1; width: parent.width; height: 1; color: "#ececec" }
            Face { visible: row.call; x: 23; y: row.line + 5; person: row.message.author }
            Text {
                visible: row.call
                x: 76; y: row.line + 11
                height: 20; verticalAlignment: Text.AlignVCenter
                textFormat: Text.StyledText
                text: row.message.localKind === "callEnded"
                    ? "<b>Call ended</b> <font color='#787878'>&nbsp; " + chat.duration(row.message.seconds ?? 0) + "</font>" : "<b>Call started</b>"
                font.family: chat.bodyFont; font.pixelSize: 13
                color: "#1e1e1e"
            }
            Head { visible: row.call; anchors.right: parent.right; anchors.rightMargin: 23; y: row.line + 15; text: row.clock }
            Head { visible: row.alert; anchors.horizontalCenter: parent.horizontalCenter; y: row.line + 12; text: row.clock }

            // --- the message
            Rectangle {
                id: talkPart
                visible: row.talk
                width: parent.width
                // border 1, padding 12, name 13, gap 4, the content, padding 10 (a followup: gap 4, content, 10)
                height: content.y + content.height + 10
                color: row.own ? "#f4f4f4" : "white"
                Rectangle { visible: row.line === 1; width: parent.width; height: 1; color: "#ececec" }
                Face { visible: !row.followup; x: 23; y: row.line + 13; person: row.message.author }
                Text {
                    visible: !row.followup
                    x: 76; y: row.line + 11
                    text: row.person
                    textFormat: Text.PlainText
                    font.family: chat.headFont; font.pixelSize: 12; font.bold: true
                    color: chat.roleColor(row.message) || "#4d000000"
                }
                Head {
                    anchors.right: parent.right; anchors.rightMargin: 23
                    y: row.line + (row.followup ? 7 : 12 + 20)
                    text: row.message.pending ? "Sending…" : row.clock
                }
                // a message naming you stands out, as Skype marked its highlights
                Rectangle { visible: row.named; x: 76; y: content.y - 1; width: content.width + 6; height: content.height + 2; radius: 3; color: "#fdf6d8" }

                Column {
                    id: content
                    x: 76; y: row.line + (row.followup ? 0 : 25) + 4
                    width: parent.width - 76 - 23 - 127
                    // the message answered, quoted above (Discord's reply)
                    Loader {
                        active: !!row.message.reply_to
                        visible: active
                        width: parent.width
                        height: active && item ? item.height : 0
                        sourceComponent: Item {
                            readonly property var answered: { row.rev; return chat.byId[row.message.reply_to] ?? null }
                            readonly property string said: answered ? (answered.text || ((answered.attachments ?? []).length ? "a file" : "")) : "an earlier message"
                            height: Math.max(20, quoted.height - quoted.extra) + 4
                            Rectangle { width: 2; height: parent.height - 4; color: "#b9cde4" }
                            Text {
                                id: quotedName
                                x: 9; y: 1; height: 20; verticalAlignment: Text.AlignVCenter
                                text: parent.answered ? parent.answered.author.name : ""
                                textFormat: Text.PlainText
                                font.family: chat.bodyFont; font.pixelSize: 11; font.bold: true
                                color: "#7b8794"
                            }
                            Words {
                                id: quoted
                                y: -3
                                x: quotedName.x + quotedName.width + (quotedName.text !== "" ? 3 : 0)
                                width: parent.width - x
                                font.pixelSize: 11; color: "#7b8794"
                                said: chat.rich(parent.said.length > 140 ? parent.said.slice(0, 140) + "…" : parent.said)
                            }
                            // a click goes to it
                            MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chat.goTo(row.message.reply_to) }
                        }
                    }
                    Item {
                        visible: row.talk && !body.said.empty
                        width: parent.width
                        height: body.height - body.extra
                        Words {
                            // Qt sets words at the foot of a 20-high line, a browser in its middle: 3 higher here
                            id: body
                            y: -3
                            width: parent.width
                            visible: row.talk
                            said: chat.rich(row.message.text, row.message.edited)
                            readonly property var part: {
                                const c = chat.chosen
                                if (!c || row.index < c.first || row.index > c.last) return null
                                return [row.index === c.first ? c.start : 0, row.index === c.last ? c.end : length]
                            }
                            onPartChanged: if (part) select(Math.min(length, part[0]), Math.min(length, part[1])); else deselect()
                            onTextChanged: if (part) select(Math.min(length, part[0]), Math.min(length, part[1]))
                        }
                    }
                    Repeater {
                        model: row.pictures.length
                        Item {
                            id: shown
                            required property int index
                            readonly property var picture: row.pictures[index]
                            readonly property size drawn: picture?.size ?? chat.fit(view1.natural.width, view1.natural.height, 320, 240) ?? Qt.size(120, 90)
                            width: drawn.width; height: drawn.height + 6
                            Picture { id: view1; width: parent.drawn.width; height: parent.drawn.height; url: shown.picture?.url ?? ""; moving: shown.picture?.moving ?? false }
                            MouseArea { anchors.fill: view1; cursorShape: Qt.PointingHandCursor; onClicked: chat.openLink(shown.picture.link) }
                        }
                    }
                    Repeater {
                        model: (row.message.stickers ?? []).filter(s => !s.url)
                        Text {
                            required property var modelData
                            height: 20; verticalAlignment: Text.AlignVCenter
                            text: "[Sticker: " + modelData.name + "]"; textFormat: Text.PlainText
                            font.family: chat.bodyFont; font.pixelSize: 13; color: "#7b8794"
                        }
                    }
                    // link previews (Discord's embeds): a coloured edge, the site, the title as a link,
                    // a few words, the picture (a video's with a play mark)
                    Repeater {
                        model: row.cards.length
                        Item {
                            id: card
                            required property int index
                            readonly property var embed: row.cards[index] ?? ({})
                            width: Math.min(343, parent.width); height: 6 + inside.height + 12 + 2
                            Rectangle { y: 6; width: parent.width; height: inside.height + 12; radius: 4; color: "#f6f8fa" }
                            Rectangle { y: 6; width: 3; height: inside.height + 12; color: card.embed.color ?? "#c9d6e6" }
                            Column {
                                id: inside
                                x: 13; y: 12
                                width: parent.width - 23
                                Text {
                                    visible: text !== ""
                                    text: card.embed.provider ?? card.embed.author ?? ""
                                    width: parent.width; elide: Text.ElideRight; textFormat: Text.PlainText
                                    height: 15; verticalAlignment: Text.AlignVCenter
                                    font.family: chat.bodyFont; font.pixelSize: 11; color: "#7b8794"
                                }
                                Text {
                                    visible: text !== ""
                                    text: card.embed.title ?? ""
                                    width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText
                                    topPadding: 3; bottomPadding: 3
                                    font.family: chat.bodyFont; font.pixelSize: 11; font.bold: true; color: "#007ec4"
                                    MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chat.openLink(card.embed.url ?? "") }
                                }
                                Words {
                                    visible: !!card.embed.description
                                    height: visible ? implicitHeight : 0
                                    width: parent.width
                                    font.pixelSize: 11; color: "#444"
                                    said: chat.rich(card.embed.description, false, 11, 15)
                                }
                                Item {
                                    visible: !!card.embed.image
                                    readonly property size drawn: chat.fit(card.embed.width, card.embed.height, 300, 170)
                                        ?? chat.fit(view2.natural.width, view2.natural.height, 300, 170) ?? Qt.size(120, 90)
                                    width: drawn.width; height: visible ? drawn.height + 6 : 0
                                    Picture { id: view2; y: 6; width: parent.drawn.width; height: parent.drawn.height; url: card.embed.image ? chat.address(card.embed.image) : "" }
                                    Rectangle {
                                        visible: !!card.embed.video
                                        anchors.centerIn: view2
                                        width: 36; height: 36; radius: 18; color: "#99000000"
                                        Text { anchors.centerIn: parent; anchors.horizontalCenterOffset: 1; text: "▶"; font.pixelSize: 16; color: "white" }
                                    }
                                    MouseArea { anchors.fill: view2; cursorShape: Qt.PointingHandCursor; onClicked: chat.openLink(card.embed.url ?? card.embed.image) }
                                }
                            }
                        }
                    }
                    // the thread started from this message (it has the message's id)
                    Text {
                        id: threadLink
                        readonly property var place: chat.store.serverChannels[row.mid]
                        visible: !!place?.parent
                        height: visible ? 20 : 0
                        verticalAlignment: Text.AlignVCenter
                        width: Math.min(implicitWidth, parent.width); elide: Text.ElideRight
                        text: visible ? place.channel.name + "  ·  " + (place.channel.count === 1 ? "1 message" : (place.channel.count ?? 0) + " messages") + "  ›" : ""
                        textFormat: Text.PlainText
                        font.family: chat.headFont; font.pixelSize: 11; color: "#007ec4"
                        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: chat.store.open(row.mid) }
                    }
                    // the reactions; a click puts yours or takes it back
                    Flow {
                        visible: (row.message.reactions ?? []).length > 0
                        width: parent.width
                        topPadding: 6
                        spacing: 4
                        Repeater {
                            model: (row.message.reactions ?? []).length
                            Rectangle {
                                id: pill
                                required property int index
                                readonly property var reaction: row.message.reactions[index] ?? ({})
                                readonly property var skypes: chat.store.prefs.showEmoticons ? chat.store.emoticonLookup[reaction.emoji] : undefined
                                width: inner.width + 14; height: 22; radius: 9
                                color: reaction.me ? "#d7e8fa" : "#f1f1f1"
                                border.color: reaction.me ? "#8fb6e3" : "#d6d6d6"
                                Row {
                                    id: inner
                                    x: 7; height: parent.height; spacing: 3
                                    Emoticon {
                                        visible: !!picture; anchors.verticalCenter: parent.verticalCenter
                                        picture: pill.reaction.custom ? { url: "https://cdn.discordapp.com/emojis/" + pill.reaction.custom + ".png?size=32" }
                                               : pill.skypes ? { id: pill.skypes } : null
                                    }
                                    Text { visible: !pill.reaction.custom && !pill.skypes; anchors.verticalCenter: parent.verticalCenter; text: pill.reaction.emoji ?? ""; font.pixelSize: 13 }
                                    Text { anchors.verticalCenter: parent.verticalCenter; text: pill.reaction.count ?? ""; font.family: chat.bodyFont; font.pixelSize: 11; color: "#1e1e1e" }
                                }
                                MouseArea {
                                    anchors.fill: parent; cursorShape: Qt.PointingHandCursor
                                    onClicked: chat.store.react(row.message, pill.reaction.emoji ?? "", pill.reaction.custom ?? "", !pill.reaction.me)
                                }
                            }
                        }
                    }
                }
            }

            // --- an alert's words, in the middle
            Text {
                visible: row.alert
                y: row.line + 29; height: 20
                x: 23; width: parent.width - 46
                horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter
                elide: Text.ElideRight
                text: row.message.system ?? ""; textFormat: Text.PlainText
                font.family: chat.bodyFont; font.pixelSize: 13; font.bold: true
                color: "#4d000000"
            }

            // --- files that aren't pictures: Skype's file transfer
            Rectangle {
                id: filePart
                visible: row.files.length > 0
                y: row.talk ? talkPart.height : 0
                width: parent.width
                readonly property int line: row.talk || row.index > 0 ? 1 : 0
                height: line + 12 + 13 + 11 + 1 + 10 + list.height + 7
                color: row.own ? "#f4f4f4" : "white"
                Rectangle { visible: parent.line === 1; width: parent.width; height: 1; color: "#ececec" }
                Face { x: 22; y: parent.line + 13; person: row.message.author }
                Text {
                    x: 76; y: parent.line + 11
                    text: row.person; textFormat: Text.PlainText
                    font.family: chat.headFont; font.pixelSize: 12; font.bold: true
                    color: "#4d000000"
                }
                Head { anchors.right: parent.right; anchors.rightMargin: 23; y: parent.line + 12; text: row.clock }
                Dots { x: 76; y: parent.line + 36; width: parent.width - 99 }
                Column {
                    id: list
                    y: parent.line + 47
                    x: 76; width: parent.width - 99
                    Repeater {
                        model: row.files.length
                        Item {
                            id: file
                            required property int index
                            readonly property var item: row.files[index] ?? ({})
                            readonly property real progress: chat.store.uploads[row.message.nonce] ?? -1
                            readonly property bool sending: !!row.message.pending
                            width: parent.width; height: sending ? 60 : 50
                            Dots { visible: file.index > 0; x: 45; width: parent.width - 45 }
                            Image { x: 0; y: 9; width: 32; height: 32; source: chat.fileIcon(file.item) }
                            Text {
                                x: 45; y: 7; width: parent.width - 45; height: 16
                                verticalAlignment: Text.AlignVCenter; elide: Text.ElideRight; textFormat: Text.PlainText
                                text: file.item.filename ?? ""
                                font.family: chat.headFont; font.pixelSize: 13
                                color: file.item.url ? "#007ec4" : "black"
                                MouseArea {
                                    width: parent.contentWidth; height: parent.height; enabled: !!file.item.url
                                    cursorShape: Qt.PointingHandCursor; onClicked: chat.openLink(file.item.url)
                                }
                            }
                            Rectangle {
                                visible: file.sending
                                x: 45; y: 27; width: parent.width - 101; height: 8; radius: 4
                                border.color: "#bfbfbf"
                                gradient: Gradient { GradientStop { position: 0; color: "#dbdbdb" } GradientStop { position: .2; color: "#e8e8e8" } GradientStop { position: 1; color: "#f0f0f0" } }
                                Rectangle {
                                    visible: file.progress >= 0
                                    width: Math.max(8, parent.width * Math.min(1, file.progress)); height: 8; radius: 4
                                    border.color: "#0e96c9"
                                    gradient: Gradient { GradientStop { position: 0; color: "#74d1f3" } GradientStop { position: .5; color: "#61ccf3" } GradientStop { position: .6; color: "#2cbbf0" } GradientStop { position: 1; color: "#12b4f0" } }
                                }
                            }
                            Head { x: 45; y: file.sending ? 39 : 23; text: file.sending ? (file.progress >= 0 ? Math.round(file.progress * 100) + "%" : "Sending…") : chat.sizeText(file.item.size) }
                        }
                    }
                }
            }
        }
    }
    // a preview's picture may be a path in a test
    function address(url) { return url.startsWith("/") ? "file://" + url : url }
    // to a message on the page, if it is here
    function goTo(id) {
        const at = rowOf(String(id))
        if (at < 0) return
        view.following = false
        view.positionViewAtIndex(at, ListView.Center)
    }

    // who is typing here, until its time is up (or a message comes)
    property string typist: ""
    Timer { id: typingEnd; onTriggered: chat.typist = "" }
    function lookTyping() {
        const typing = store.typing[channel]
        const left = typing ? typing.until - Date.now() : 0
        typist = left > 0 ? store.person(typing.user).name : ""
        if (left > 0) { typingEnd.interval = left; typingEnd.restart() }
    }

    Connections {
        target: chat.store
        function onMessageAdded(channel, message) {
            if (channel !== chat.channel) return
            chat.sync(message.id)
            if (view.following || message.author.id === chat.store.me?.id) { view.following = true; chat.toEnd() }
        }
        function onHistoryLoaded(channel, older) {
            if (channel !== chat.channel) return
            // an older page comes in above: what was at the top stays where it was
            let top = older ? view.indexAt(10, view.contentY + 1) : -1
            const item = top >= 0 ? view.itemAtIndex(top) : null
            const kept = item && !view.following ? { mid: item.mid, by: view.contentY - item.y } : null
            chat.sync()
            if (kept) {
                view.positionViewAtIndex(chat.rowOf(kept.mid), ListView.Beginning)
                view.contentY += kept.by
            }
            if (!older) { view.following = true; chat.toEnd() }
        }
        function onMessageChanged(channel, id) { if (channel === chat.channel) chat.sync(id) }
        function onTypingChanged() { chat.lookTyping() }
    }
}
