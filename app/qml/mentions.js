// People (and channels) named in the message field. The field shows "@Name"; beside its text a
// list of marks says which of its words are mentions: {from, to, label, raw}, raw being what
// Discord takes, "<@id>". Only a chosen name is a mention: the same letters typed stay letters.
.pragma library

const longest = 32          // Discord's longest name

// what is being typed at the cursor after one of the signs: {at, sign, words}, or null
function asked(text, cursor, marks, signs) {
    for (let i = cursor - 1; i >= 0 && cursor - i <= longest + 1; i--) {
        const c = text[i]
        if (c === "\n") return null
        // (a sign inside a word is an address, or part of a name)
        if (!signs.includes(c) || (i > 0 && !/[\s(\[{"'“‘«*_~|>]/.test(text[i - 1]))) continue
        if (marks.some(m => i >= m.from && i < m.to)) return null
        const words = text.slice(i + 1, cursor)
        // these two are Discord's own words, not somebody's name
        if (/^\s/.test(words) || (c === "@" && /^(everyone|here)$/i.test(words))) return null
        return { at: i, sign: c, words: words }
    }
    return null
}

// those whose name or username goes with the words, the closest first; the rest in their order
function matching(list, words) {
    const w = words.toLowerCase()
    if (w === "") return list
    const near = one => {
        const name = one.name.toLowerCase(), user = (one.username ?? "").toLowerCase()
        return name.startsWith(w) ? 0 : user.startsWith(w) ? 1 : (" " + name).includes(" " + w) ? 2
            : w.length > 1 && !/\s/.test(w) && (name.includes(w) || user.includes(w)) ? 3 : -1
    }
    return list.map((one, n) => ({ one: one, n: n, near: near(one) })).filter(e => e.near >= 0)
        .sort((a, b) => a.near - b.near || a.n - b.n).map(e => e.one)
}

// the marks after the text went from `was` to `now`, the cursor at the end of the change: those
// beside it move along, those it touched are words again
function follow(marks, was, now, cursor) {
    if (!marks.length || was === now) return marks
    let tail = 0, head = 0
    const most = Math.min(was.length, now.length - cursor)
    while (tail < most && was[was.length - 1 - tail] === now[now.length - 1 - tail]) tail++
    const left = Math.min(was.length, now.length) - tail
    while (head < left && was[head] === now[head]) head++
    const end = was.length - tail, by = now.length - was.length
    return marks.filter(m => m.to <= head || m.from >= end)
        .map(m => m.from >= end ? Object.assign({}, m, { from: m.from + by, to: m.to + by }) : m)
        .filter(m => now.slice(m.from, m.to) === m.label)
}

// the field's text as Discord takes it
function written(text, marks) {
    let out = "", at = 0
    for (const m of marks.slice().sort((a, b) => a.from - b.from)) { out += text.slice(at, m.from) + m.raw; at = m.to }
    return out + text.slice(at)
}
// and back: {text, marks}. nameOf(sign, id): the words shown, sign and all; "" leaves it as it is
function read(raw, nameOf) {
    const marks = [], each = /<(@[!&]?|#)(\d+)>/g
    let text = "", at = 0, m
    while ((m = each.exec(raw)) !== null) {
        const label = nameOf(m[1], m[2])
        if (!label) continue
        text += raw.slice(at, m.index)
        marks.push({ from: text.length, to: text.length + label.length, label: label, raw: m[0] })
        text += label
        at = m.index + m[0].length
    }
    return { text: text + raw.slice(at), marks: marks }
}
