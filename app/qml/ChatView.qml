// The conversation itself: Skype 6's own chat style (Panamericana), the page Skype showed
// in WebKit, here in QtWebEngine. Messages are its templates (InMessage.html, OutMessage.html
// and their Followup kinds for a run from one sender; InTransfer/OutTransfer for files;
// CallStart/CallEnd; Alert for Discord's system lines) filled in, then handed to its script:
// SCS.conv.appendItem / typingUpdate.
// In a message: Skype's emoticons for its shortcuts and for Unicode emoji (Skymu's reading),
// Discord's mentions as names, the message answered quoted above, reactions under it.
// A right click on a message opens its menu (Reply, Quote, Edit, Remove, Copy).

import QtQuick
import QtWebEngine

WebEngineView {
    id: chat

    required property var store
    property string channel: ""
    property bool pageReady: false
    // the menu's target, set by a right click on a message
    signal messageMenu(var message, string selection, string link, point at)

    readonly property url styleUrl: projectUrl + "chat-style/"
    readonly property var templates: ({
        "in": core.readText("chat-style/templates/InMessage.html"),
        "out": core.readText("chat-style/templates/OutMessage.html"),
        "inFollowup": core.readText("chat-style/templates/InFollowupMessage.html"),
        "outFollowup": core.readText("chat-style/templates/OutFollowupMessage.html"),
        "typing": core.readText("chat-style/templates/Typing.html"),
        "callStart": core.readText("chat-style/templates/CallStart.html"),
        "callEnd": core.readText("chat-style/templates/CallEnd.html"),
        "inTransfer": core.readText("chat-style/templates/InTransfer.html"),
        "outTransfer": core.readText("chat-style/templates/OutTransfer.html"),
        "subTransfer": core.readText("chat-style/templates/InSubTransfer.html"),
        "transferHead": core.readText("chat-style/templates/TransferHead.html"),
        "alert": core.readText("chat-style/templates/Alert.html"),
    })
    // a run of messages from one sender within this long reads as one, as Skype grouped them
    readonly property int followupMs: 5 * 60 * 1000

    backgroundColor: "white"
    settings.localContentCanAccessRemoteUrls: true
    settings.localContentCanAccessFileUrls: true

    function escapeHtml(text) {
        return String(text).replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;")
    }
    function fill(template, values) {
        return template.replace(/%(\w+)%/g, (whole, key) => key in values ? values[key] : whole)
    }
    function emoticon(id, text) {
        return '<span class="emo emo-' + id + '" title="' + escapeHtml(text) + '">' + escapeHtml(text) + '</span>'
    }
    // where a server's channel is, for its people's and channels' names
    readonly property var place: store.serverChannels[channel] ?? null
    function nameOf(user) {
        const person = store.person(user)
        return person && person.name ? person.name : "someone"
    }
    function channelName(id) {
        const where = store.serverChannels[id]
        return where ? where.channel.name : "channel"
    }

    // links, Discord's <@user> <#channel> <:emoji:id>, Skype's shortcuts and Unicode emoji
    readonly property var tokens: new RegExp("(https?://[^\\s<]+)|<(@!?|#|@&)(\\d+)>|<(a?):(\\w+):(\\d+)>|("
        + store.emoticonPattern.source + ")", "g")
    function richText(raw) {
        const text = raw ?? ""
        let html = ""
        let at = 0
        tokens.lastIndex = 0
        let found
        while ((found = tokens.exec(text)) !== null) {
            if (found[0] === "") { tokens.lastIndex++; continue }
            html += escapeHtml(text.slice(at, found.index))
            at = found.index + found[0].length
            if (found[1]) {
                html += '<a href="' + escapeHtml(found[1]) + '">' + escapeHtml(found[1]) + '</a>'
            } else if (found[2]) {
                const kind = found[2], id = found[3]
                const label = kind === "#" ? "#" + channelName(id) : kind === "@&" ? "@role" : "@" + nameOf(id)
                const mine = store.me && id === store.me.id
                html += '<span class="highlight"' + (mine ? '' : ' style="background:rgba(0,175,240,0.15)"') + '>' + escapeHtml(label) + '</span>'
            } else if (found[5]) {
                const url = "https://cdn.discordapp.com/emojis/" + found[6] + (found[4] ? ".gif" : ".png") + "?size=40"
                html += '<img src="' + url + '" title=":' + escapeHtml(found[5]) + ':" style="width:20px;height:20px;vertical-align:bottom">'
            } else if (found[7]) {
                html += store.prefs.showEmoticons ? emoticon(store.emoticonLookup[found[7]], found[7]) : escapeHtml(found[7])
            }
        }
        html += escapeHtml(text.slice(at))
        return html.replace(/\n/g, "<br>")
    }

    function sizeText(bytes) {
        if (!bytes) return ""
        if (bytes < 1024) return bytes + " bytes"
        if (bytes < 1024 * 1024) return Math.round(bytes / 1024) + " KB"
        return (bytes / 1024 / 1024).toFixed(1) + " MB"
    }
    function fileIcon(attachment) {
        const type = attachment.type ?? ""
        const name = (attachment.filename ?? "").toLowerCase()
        const kind = type.startsWith("image/") ? "image" : type.startsWith("audio/") ? "audio"
            : type.startsWith("video/") ? "video" : type === "application/pdf" ? "pdf"
            : /\.(zip|rar|7z|tar|gz|xz|zst)$/.test(name) ? "archive" : "file"
        return "filetypes/" + kind + ".png"
    }

    // the message answered, quoted above (Discord's reply), and the reactions under
    function quote(message) {
        if (!message.reply_to) return ""
        const answered = (store.messages[message.channel] ?? []).find(m => m.id === message.reply_to)
        const who = answered ? answered.author.name : ""
        const said = answered ? (answered.text || ((answered.attachments ?? []).length ? "a file" : "")) : "an earlier message"
        return '<div style="border-left:2px solid #b9cde4;padding:0 0 0 7px;margin:0 0 4px;color:#7b8794;font-size:11px">'
            + (who ? '<b>' + escapeHtml(who) + '</b> ' : '') + richText(said.length > 140 ? said.slice(0, 140) + "…" : said) + '</div>'
    }
    function reactions(message) {
        const list = message.reactions ?? []
        if (!list.length) return ""
        let html = '<div style="margin-top:4px">'
        for (const reaction of list) {
            const face = reaction.custom
                ? '<img src="https://cdn.discordapp.com/emojis/' + reaction.custom + '.png?size=32" style="width:16px;height:16px;vertical-align:middle">'
                : (store.emoticonLookup[reaction.emoji] && store.prefs.showEmoticons
                   ? emoticon(store.emoticonLookup[reaction.emoji], reaction.emoji) : escapeHtml(reaction.emoji ?? ""))
            // a click puts your own or takes it back (read through the console below)
            const said = JSON.stringify(["react", message.id, reaction.emoji ?? "", reaction.custom ?? "", !reaction.me])
            html += '<span onclick=\'console.log("dialtone:" + ' + escapeHtml(JSON.stringify(said)) + ')\' style="cursor:pointer;display:inline-block;margin:0 4px 0 0;padding:0 6px;border-radius:9px;line-height:20px;font-size:11px;'
                + (reaction.me ? 'background:#d7e8fa;border:1px solid #8fb6e3;' : 'background:#f1f1f1;border:1px solid #d6d6d6;')
                + '">' + face + ' ' + reaction.count + '</span>'
        }
        return html + '</div>'
    }

    // link previews (Discord's embeds), as a card under the message: a coloured edge, the site,
    // the title as a link, a few words, the picture (a video's with a play mark)
    function previews(message) {
        let html = ""
        for (const embed of message.embeds ?? []) {
            if (!embed.title && !embed.description && !embed.image) continue
            // a picture link alone: just the picture
            if ((embed.kind === "image" || embed.kind === "gifv") && embed.image) {
                html += '<br><a href="' + escapeHtml(embed.url ?? embed.image) + '"><img src="' + escapeHtml(embed.image) + '" style="max-width:320px;max-height:240px;border-radius:3px"></a>'
                continue
            }
            const picture = embed.image ? '<a href="' + escapeHtml(embed.url ?? embed.image) + '" style="position:relative;display:block;margin-top:6px">'
                + '<img src="' + escapeHtml(embed.image) + '" style="max-width:300px;max-height:170px;border-radius:3px;display:block">'
                + (embed.video ? '<span style="position:absolute;left:50%;top:50%;margin:-18px 0 0 -18px;width:36px;height:36px;border-radius:18px;background:rgba(0,0,0,.6);color:white;font-size:16px;line-height:36px;text-align:center">▶</span>' : '')
                + '</a>' : ""
            html += '<div style="margin:6px 0 2px;padding:6px 10px;max-width:320px;border-left:3px solid ' + (embed.color ?? "#c9d6e6")
                + ';background:#f6f8fa;border-radius:0 4px 4px 0;font-size:11px;line-height:15px">'
                + (embed.provider || embed.author ? '<div style="color:#7b8794">' + escapeHtml(embed.provider ?? embed.author) + '</div>' : '')
                + (embed.title ? '<div style="font-weight:bold;margin:2px 0"><a href="' + escapeHtml(embed.url ?? "#") + '">' + escapeHtml(embed.title) + '</a></div>' : '')
                + (embed.description ? '<div style="color:#444">' + richText(embed.description) + '</div>' : '')
                + picture + '</div>'
        }
        return html
    }

    // the colour of a server member's highest coloured role, unless turned off
    function roleColor(message) {
        if (!store.prefs.roleColors || !place) return ""
        const theirs = message.author_roles ?? []
        const role = (place.server.roles ?? []).find(r => theirs.includes(r[0]))
        return role ? role[1] : ""
    }

    function body(message) {
        let html = quote(message) + richText(message.text)
        for (const attachment of message.attachments ?? []) {
            const url = attachment.url ?? ""
            if ((attachment.type ?? "").startsWith("image/") && url) {
                html += '<br><a href="' + url + '"><img src="' + url + '" style="max-width:320px;max-height:240px;border-radius:3px"></a>'
            }
        }
        if (message.edited) html += ' <span style="color:#999;font-size:10px">(edited)</span>'
        html += previews(message)
        html += reactions(message)
        // a message naming you stands out, as Skype marked its highlights
        if (store.me && message.author.id !== store.me.id
            && ((message.mentions ?? []).includes(store.me.id) || message.mention_everyone))
            html = '<div style="background:#fdf6d8;margin:-2px -6px;padding:2px 6px;border-radius:3px">' + html + '</div>'
        return html
    }

    function duration(seconds) {
        if (seconds < 60) return seconds === 1 ? "1 second" : seconds + " seconds"
        const minutes = Math.floor(seconds / 60)
        const rest = seconds % 60
        return (minutes === 1 ? "1 minute" : minutes + " minutes") + (rest ? " " + (rest === 1 ? "1 second" : rest + " seconds") : "")
    }
    // a call's start (Discord's call message) or its end (written here when the call ends)
    function callHtml(message) {
        const ended = message.localKind === "callEnded"
        return fill(templates[ended ? "callEnd" : "callStart"], {
            itemId: "m" + message.id,
            userIconPath: message.author.avatar || store.image("PictureContact46"),
            time: Qt.formatTime(new Date(message.time), "HH:mm"),
            message: "<b>" + (ended ? "Call ended" : "Call started") + "</b>",
            duration: ended ? " " + duration(message.seconds ?? 0) : "",
        })
    }
    // files that aren't pictures: Skype's file transfer, done (completed), its name a link
    function transferHtml(message, own) {
        const files = (message.attachments ?? []).filter(a => !(a.type ?? "").startsWith("image/") || !a.url)
        if (!files.length) return ""
        const progress = store.uploads[message.nonce]
        const status = message.pending ? "running" : "completed"
        const one = (attachment, template) => fill(template, {
            transferStatus: status,
            transferType: fileIcon(attachment),
            name: attachment.url ? '<a href="' + attachment.url + '">' + escapeHtml(attachment.filename) + '</a>' : escapeHtml(attachment.filename),
            size: message.pending ? (progress !== undefined ? Math.round(progress * 100) + "%" : "Sending…") : sizeText(attachment.size),
            acceptTransfer: "", declineTransfer: "", tooltipCancel: "", tooltipQuicklook: "", tooltipReveal: "",
        }).replace(/<button[^>]*>(<span><\/span>)?<\/button>/g, "")
        const head = fill(templates.transferHead, {
            userIconPath: message.author.avatar || store.image("PictureContact46"),
            sender: escapeHtml(message.author.name),
            time: Qt.formatTime(new Date(message.time), "HH:mm"),
            transferHeadStatus: "",
        })
        const main = one(files[0], '<div class="main instance %transferStatus%"><img class="icon" src="%transferType%" /><span class="name">%name%</span><span class="size">%size%</span></div>')
        const subs = files.slice(1).map(f => one(f, templates.subTransfer)).join("")
        return fill(templates[own ? "outTransfer" : "inTransfer"], {
            itemId: "f" + message.id,
            transferHead: head,
            transferStatus: status, transferProgress: "",
            transferType: fileIcon(files[0]),
            name: main.match(/<span class="name">([\s\S]*?)<\/span>/)[1],
            size: main.match(/<span class="size">([\s\S]*?)<\/span>/)[1],
            subTransfers: subs,
            sender: escapeHtml(message.author.name),
            senderScreenName: escapeHtml(message.author.username ?? ""),
            senderLinkURL: "#",
            userIconPath: message.author.avatar || store.image("PictureContact46"),
            time: Qt.formatTime(new Date(message.time), "HH:mm"),
            transferHeadStatus: "",
            acceptTransfer: "", declineTransfer: "", tooltipCancel: "", tooltipQuicklook: "", tooltipReveal: "",
        }).replace(/<button[^>]*>(<span><\/span>)?<\/button>/g, "")
    }

    function itemHtml(message, previous) {
        if (message.kind === 3 || message.localKind === "callEnded") return callHtml(message)
        // Discord's own lines (joins, pins, renames): Skype's grey alert
        if (message.system) return fill(templates.alert, {
            itemId: "m" + message.id, time: Qt.formatTime(new Date(message.time), "HH:mm"), message: escapeHtml(message.system) })
        const own = store.me && message.author.id === store.me.id
        const followup = previous && !previous.system && previous.author.id === message.author.id && message.time - previous.time < followupMs
        const files = transferHtml(message, own)
        const hasWords = (message.text ?? "") !== "" || (message.attachments ?? []).some(a => (a.type ?? "").startsWith("image/") && a.url)
        if (!hasWords && files) return files
        const template = templates[(own ? "out" : "in") + (followup ? "Followup" : "")]
        const color = roleColor(message)
        const name = escapeHtml(message.author_nick || message.author.name)
        return fill(template, {
            itemId: "m" + message.id,
            messageStatus: message.pending ? "pending" : "",
            sender: color ? '<span style="color:' + color + '">' + name + '</span>' : name,
            senderScreenName: escapeHtml(message.author.username ?? message.author.name),
            senderLinkURL: "#",
            userIconPath: message.author.avatar || store.image("PictureContact46"),
            time: Qt.formatTime(new Date(message.time), "HH:mm"),
            tooltipActions: "",
            message: body(message),
        }) + files
    }

    function js(call) {
        if (pageReady) runJavaScript(call)
    }

    // the whole conversation again (a new conversation, or a page of history)
    // the messages on the page, to find the old top after an older page comes
    property var shownIds: []
    function reload() {
        pageReady = false
        const list = channel !== "" ? (store.messages[channel] ?? []) : []
        shownIds = list.map(m => m.id)
        let items = ""
        for (let i = 0; i < list.length; i++) items += itemHtml(list[i], list[i - 1])
        // the top reached: older messages asked for (through the console, read below)
        const extra = '<script>document.addEventListener("scroll",function(){var e=document.scrollingElement;if(e&&e.scrollTop<60)console.log("dialtone:older")},true)</script>'
            + '<link rel="stylesheet" href="emoticons.css" type="text/css">'
            // everyone's picture, yours too; a missing one is Skype's own silhouette
            + '<style>#conversation .message.out .avatar{display:block}#conversation .message.followup .avatar{display:none}</style>'
            + (store.prefs.animateEmoticons ? "" : "<style>span.emo{animation:none!important}</style>")
        const page = core.readText("chat-style/Conversation.html").replace("</head>", extra + "</head>").replace("%@", items)
        loadHtml(page, styleUrl)
    }

    onChannelChanged: reload()
    // a typing line goes away once its time is up (or a message comes)
    // a file's progress redraws at most twice a second
    Timer { id: progressRedraw; interval: 500; onTriggered: chat.reload() }
    Timer { id: typingEnd; interval: 9000; onTriggered: chat.js("SCS.conv.typingUpdate('', 'hide', false)") }
    // after an older page, the message that was at the top stays where it was
    property string keepAtTop: ""
    onLoadingChanged: request => {
        if (request.status === WebEngineView.LoadSucceededStatus) {
            pageReady = true
            if (keepAtTop !== "") {
                runJavaScript("(function(){var e=document.getElementById(" + JSON.stringify(keepAtTop) + ");if(e)e.scrollIntoView(true);else SCS.conv.scrollToEnd()})()")
                keepAtTop = ""
            } else runJavaScript("SCS.conv.scrollToEnd()")
        }
    }
    onJavaScriptConsoleMessage: (level, message) => {
        if (message === "dialtone:older" && channel !== "") store.loadOlder(channel)
        if (message.startsWith("dialtone:[")) {
            let said
            try { said = JSON.parse(message.slice(6)) } catch (error) { return }
            if (said[0] === "react") {
                const target = (store.messages[channel] ?? []).find(m => m.id === said[1])
                if (target) store.react(target, said[2], said[3], said[4])
            }
        }
    }
    // links open in the browser, not in the chat
    onNavigationRequested: request => {
        if (request.navigationType === WebEngineNavigationRequest.LinkClickedNavigation) {
            request.reject()
            const url = request.url.toString()
            // a Discord invite opens here, as a server to join
            const invite = url.match(/^https?:\/\/(?:www\.)?(?:discord\.gg|discord(?:app)?\.com\/invite)\/([A-Za-z0-9-]+)/)
            if (invite) { store.lookAtInvite(invite[1]); store.inviteAsked(); return }
            if (!url.endsWith("#")) Qt.openUrlExternally(request.url)
        }
    }
    onNewWindowRequested: request => Qt.openUrlExternally(request.requestedUrl)

    // the message under a right click gets Skype's menu, not the browser's
    onContextMenuRequested: request => {
        request.accepted = true
        const x = request.position.x, y = request.position.y
        const selection = request.selectedText
        const link = request.linkUrl.toString()
        runJavaScript("(function(){var e=document.elementFromPoint(" + x + "," + y + ");"
            + "while(e&&!(e.id&&/^[mf]/.test(e.id)&&e.classList&&e.classList.contains('item')))e=e.parentElement;"
            + "return e?e.id:''})()", id => {
            const wanted = (id ?? "").slice(1)
            const message = (chat.store.messages[chat.channel] ?? []).find(m => m.id === wanted)
            chat.messageMenu(message ?? null, selection, link, Qt.point(x, y))
        })
    }

    Connections {
        target: chat.store
        function onMessageAdded(channel, message) {
            if (channel !== chat.channel) return
            const list = chat.store.messages[channel]
            const index = list.findIndex(m => m.id === message.id)
            // a sent message taking its stand-in's place redraws the conversation
            if (message.nonce && index >= 0 && index < list.length - 1) { chat.reload(); return }
            chat.js("SCS.conv.appendItem(" + JSON.stringify(chat.itemHtml(message, list[index - 1])) + ", true)")
        }
        function onHistoryLoaded(channel, older) {
            if (channel !== chat.channel) return
            if (older) {
                // the first message shown before this page came
                const list = chat.store.messages[channel] ?? []
                const firstOld = list.find(m => chat.shownIds.includes(m.id))
                chat.keepAtTop = firstOld ? "m" + firstOld.id : ""
            }
            chat.reload()
        }
        function onMessageChanged(channel) {
            if (channel === chat.channel) chat.reload()
        }
        function onUploadsChanged() {
            if ((chat.store.messages[chat.channel] ?? []).some(m => m.pending)) progressRedraw.start()
        }
        // "… is typing", Skype's own line at the end of the chat
        function onTypingChanged() {
            const typing = chat.store.typing[chat.channel]
            if (typing && typing.until > Date.now()) {
                const who = chat.store.person(typing.user).name
                chat.js("SCS.conv.typingUpdate(" + JSON.stringify(chat.templates.typing.replace("%message%", chat.escapeHtml(who) + " is typing…")) + ", 'show', false)")
                typingEnd.restart()
            } else {
                chat.js("SCS.conv.typingUpdate('', 'hide', false)")
            }
        }
    }
    Connections {
        target: chat.store.prefs
        function onShowEmoticonsChanged() { chat.reload() }
        function onAnimateEmoticonsChanged() { chat.reload() }
        function onRoleColorsChanged() { chat.reload() }
    }
}
