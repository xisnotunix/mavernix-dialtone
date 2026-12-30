// Discord's markdown, read into a tree (no Qt here). Blocks:
//   {t: "text" | "quote" | "h1" | "h2" | "h3" | "small" | "code" | "item", nodes, text (code), depth (item)}
// and inside them nodes:
//   {t: "text", s}            words that may still hold links, mentions and emoticons
//   {t: "raw", s}             words as they are (an escaped sign)
//   {t: "code", s}
//   {t: "link", url, nodes}   [words](address)
//   {t: "b" | "i" | "u" | "s" | "spoiler", nodes}
.pragma library

const wordy = /[0-9A-Za-z_\u00c0-\u1fff\u2c00-\ud7ff]/
const deepest = 12

// what is kept whole while looking for signs: an address, a mention, a server's emoji
const whole = /https?:\/\/[^\s<]+|<(?:@!?|#|@&)\d+>|<a?:\w+:\d+>/y
const bare = /<(https?:\/\/[^\s<>]+)>/y
const masked = /\[((?:\\.|[^\[\]\\\n])+)\]\(<?(https?:\/\/[^\s<>()]+(?:\([^\s<>()]*\)[^\s<>()]*)*)>?\)/y
function match(pattern, text, at) { pattern.lastIndex = at; return pattern.exec(text) }

// `code` starting here: {s, end}, or null
function codeAt(text, at) {
    let n = 0
    while (text[at + n] === "`") n++
    if (!n) return null
    let i = at + n
    while ((i = text.indexOf("`", i)) >= 0) {
        let m = 0
        while (text[i + m] === "`") m++
        if (m === n && i > at + n) {
            let s = text.slice(at + n, i)
            if (n >= 3) s = fenced(s)
            else if (/^\s*`|`\s*$/.test(s)) s = s.replace(/^ | $/g, "")
            return { s: s, end: i + m }
        }
        i += m
    }
    return null
}
// a fence's inside, without its language's name and the empty lines round it
function fenced(s) { return s.replace(/^[a-zA-Z0-9_+\-.#]+\n(?=[\s\S]*\S)/, "").replace(/^\n+|\n+$/g, "") }

// where a sign that opened before `at` closes, or -1
function closes(text, at, sign) {
    for (let i = at; i < text.length; i++) {
        const c = text[i]
        if (c === "\\") { i++; continue }
        if (c === "`") { const code = codeAt(text, i); if (code) { i = code.end - 1; continue } while (text[i + 1] === "`") i++; continue }
        if (c !== sign[0]) continue
        if (sign.length === 2) {
            if (text[i + 1] !== c) continue
            // ***both***: the last two close
            if (c !== "|" && c !== "~" && text[i + 2] === c) continue
            if (i > at) return i
            i++
        } else {
            if (text[i + 1] === c) { i++; if (text[i + 1] === c) i--; else continue }
            if (i === at || /\s/.test(text[i - 1])) continue
            if (c === "_" && wordy.test(text[i + 1] ?? " ")) continue
            return i
        }
    }
    return -1
}
const signs = [["||", "spoiler"], ["**", "b"], ["__", "u"], ["~~", "s"], ["*", "i"], ["_", "i"]]

// keep(text, at): how many letters an emoticon made of these signs takes here, else 0
function inline(text, keep, depth) {
    const nodes = [], dead = {}
    let words = ""
    const flush = () => { if (words !== "") nodes.push({ t: "text", s: words }); words = "" }
    if ((depth ?? 0) > deepest) return text === "" ? [] : [{ t: "text", s: text }]
    for (let i = 0; i < text.length;) {
        const c = text[i]
        let m
        if (c === "\\" && i + 1 < text.length && /[!-\/:-@\[-`{-~]/.test(text[i + 1])) {
            flush(); nodes.push({ t: "raw", s: text[i + 1] }); i += 2; continue
        }
        if (c === "¯" && text.startsWith("¯\\_(ツ)_/¯", i)) { flush(); nodes.push({ t: "raw", s: "¯\\_(ツ)_/¯" }); i += 9; continue }
        if ((c === "h" || c === "<") && (m = match(whole, text, i))) { words += m[0]; i += m[0].length; continue }
        if (c === "<" && (m = match(bare, text, i))) { words += m[1]; i += m[0].length; continue }
        if (c === "[" && (m = match(masked, text, i))) {
            flush()
            // words that pass for another address: shown as written
            if (/https?:\/\/|\w\.\w{2,}/i.test(m[1])) words += m[0]
            else nodes.push({ t: "link", url: m[2], nodes: inline(m[1], keep, (depth ?? 0) + 1) })
            i += m[0].length; continue
        }
        if (c === "`" && (m = codeAt(text, i))) { flush(); nodes.push({ t: "code", s: m.s }); i = m.end; continue }
        const kept = keep ? keep(text, i) : 0
        if (kept) { words += text.slice(i, i + kept); i += kept; continue }
        let done = false
        for (const [sign, kind] of signs) {
            if (c !== sign[0] || !text.startsWith(sign, i) || dead[sign]) continue
            const from = i + sign.length
            if (sign.length === 1 && (/\s/.test(text[from] ?? " ") || text[from] === c || (c === "_" && i > 0 && wordy.test(text[i - 1])))) continue
            const end = closes(text, from, sign)
            if (end < 0) { dead[sign] = true; continue }
            flush()
            nodes.push({ t: kind, nodes: inline(text.slice(from, end), keep, (depth ?? 0) + 1) })
            i = end + sign.length; done = true
            break
        }
        if (!done) { words += c; i++ }
    }
    flush()
    return nodes
}

// the outermost spoilers' and fences' places: [{from, to, code}]
function stretches(text) {
    const found = []
    for (let i = 0; i < text.length; i++) {
        if (text[i] === "\\") { i++; continue }
        if (text[i] === "`") {
            const code = codeAt(text, i)
            if (code) { if (text.startsWith("```", i)) found.push({ from: i, to: code.end, code: code.s }); i = code.end - 1 }
            else while (text[i + 1] === "`") i++
        } else if (text[i] === "|" && text[i + 1] === "|") {
            const end = closes(text, i + 2, "||")
            if (end >= 0) { found.push({ from: i, to: end + 2 }); i = end + 1 } else i++
        }
    }
    return found
}
function blocks(text, keep) {
    const list = [], held = stretches(text)
    let plainFrom = 0
    const add = block => { if (block.t === "code" ? block.text !== "" : block.nodes.length) list.push(block) }
    // (one line's end goes with the block beside it, as the block starts a line of its own)
    const plain = (to, before) => {
        let s = text.slice(plainFrom, to)
        if (before && s.endsWith("\n")) s = s.slice(0, -1)
        if (s !== "") add({ t: "text", nodes: inline(s, keep) })
    }
    // the end of the line at i; a spoiler or a fence it opens is taken whole
    const lineEnd = i => {
        let end = text.indexOf("\n", i)
        for (;;) {
            if (end < 0) return text.length
            const over = held.find(h => h.from < end && h.to > end)
            if (!over) return end
            end = text.indexOf("\n", over.to)
        }
    }
    let i = 0
    while (i < text.length) {
        const start = i, end = lineEnd(i), line = text.slice(i, end)
        let m
        const take = (block, to) => { plain(start, true); add(block); i = Math.min(text.length, to + 1); plainFrom = i }
        if ((m = /^>>> ([\s\S]*)/.exec(line))) { take({ t: "quote", nodes: inline(text.slice(i + 4), keep) }, text.length); continue }
        if (/^> /.test(line)) {
            const said = []
            let last = end
            for (let j = i; j < text.length && text.startsWith("> ", j);) { last = lineEnd(j); said.push(text.slice(j + 2, last)); j = last + 1 }
            const nodes = inline(said.join("\n"), keep)
            if (nodes.length) { take({ t: "quote", nodes: nodes }, last); continue }
        }
        if ((m = /^(#{1,3}) +(\S[\s\S]*)/.exec(line))) { take({ t: "h" + m[1].length, nodes: inline(m[2], keep) }, end); continue }
        if ((m = /^-# +(\S[\s\S]*)/.exec(line))) { take({ t: "small", nodes: inline(m[1], keep) }, end); continue }
        if ((m = /^( *)([-*]|\d{1,9}\.) +(\S[\s\S]*)/.exec(line))) {
            const mark = m[2].length > 1 ? m[2] : "•"
            take({ t: "item", depth: Math.min(5, m[1].length >> 1), mark: mark, sign: m[2], nodes: inline(m[3], keep) }, end); continue
        }
        // a fence in this line: a block of its own
        const fence = held.find(h => h.code !== undefined && h.from >= start && h.from < end)
        if (fence) {
            plain(fence.from, true); add({ t: "code", text: fence.code })
            i = text[fence.to] === "\n" ? fence.to + 1 : fence.to; plainFrom = i; continue
        }
        i = end + 1
    }
    if (plainFrom < text.length) plain(text.length, false)
    return list
}

// the words alone, for one-line places (notifications, search, the quoted answer); what a
// spoiler hides stays hidden
function plain(text) {
    const words = nodes => nodes.map(n => n.t === "spoiler" ? "▇▇▇" : n.nodes ? words(n.nodes) : n.s).join("")
    return blocks(String(text ?? "")).map(b => b.t === "code" ? b.text : (b.t === "item" ? b.mark + " " : "") + words(b.nodes)).join("\n")
}
