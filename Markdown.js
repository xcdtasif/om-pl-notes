// Turns one line of Markdown into the small HTML subset Text.StyledText draws,
// plus shaded spans for inline code, which take Text.RichText.
// `colors` holds the accent and the shade behind code.
// Everything from the note is escaped, so a note can't add markup of its own or
// load anything. What isn't supported, like images, is shown as it's written.
//
// With a `map`, the functions also add to it the column in the source of every
// character they show, `at` being the column their text starts at.

function escapeHtml(text) {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/\t/g, "&nbsp;&nbsp;")
    .replace(/ {2,}/g, (run) => "&nbsp;".repeat(run.length))
}

function plain(text, map, at) {
  if (map)
    for (let i = 0; i < text.length; i++) {
      map.push(at + i)
      if (text[i] === "\t") map.push(at + i)
    }
  return escapeHtml(text)
}

// Alternatives in order: escape, code, image or link, bold, strikethrough,
// italic, address. Qt's JavaScript has no lookbehind, so inline() checks
// what comes before an underscore.
const inlinePattern =
  /\\([\\`*_~[\]#>-])|`([^`]+)`|!?\[([^\]]+)\]\(([^()\s]*(?:\([^()\s]*\)[^()\s]*)*)\)|\*\*(?=\S)(.+?)\*\*(?!\*)|__(?=\S)(.+?)__(?!\w)|~~(?=\S)(.+?)~~|\*(?=[^\s*])([^*]+)\*|_(?=[^\s_])([^_]+)_(?!\w)|(https?:\/\/(?:\([^\s()<>]*\)|[^\s()<>])*(?:\([^\s()<>]*\)|[^\s()<>.,;:!?'"*_~\]]))/

// Only web and mail addresses are followed, so a note can't open a local file
// or start a program.
function isFollowable(url) {
  return /^(https?:\/\/|mailto:)[^\s]+$/i.test(url)
}

// What `pick` finds in the innermost match at a column of a line of source, or "".
function findAt(line, column, pick) {
  let start = 0
  let match
  while ((match = inlinePattern.exec(line.slice(start)))) {
    const from = start + match.index
    const end = from + match[0].length
    if (from > column) return ""
    const found = pick(match)
    if (column < end && found) return found
    // Look inside bold and the like, which can hold a link of its own.
    start = column < end ? from + 1 : end
  }
  return ""
}

function linkAt(line, column) {
  return findAt(line, column, (match) => {
    const url = match[4] || match[10] || ""
    return isFollowable(url) ? url : ""
  })
}

function codeAt(line, column) {
  return findAt(line, column, (match) => match[2] || "")
}

function inline(text, colors, map, at) {
  let html = ""
  let before = ""
  let match
  while ((match = inlinePattern.exec(text))) {
    const [
      all,
      escaped,
      code,
      link,
      url,
      bold,
      bold2,
      strike,
      italic,
      italic2,
      bare,
    ] = match
    const from = at + match.index
    // How much of the text is dealt with, up to the end of the match or less.
    let used = all.length
    html += plain(text.slice(0, match.index), map, at)
    if (match.index > 0) before = text[match.index - 1]
    if (all[0] === "_" && /\w/.test(before)) {
      // Underscores inside a word are part of it, as in snake_case.
      used = /^_+/.exec(all)[0].length
      html += plain(all.slice(0, used), map, from)
    } else if (escaped) html += plain(escaped, map, from + 1)
    else if (code) {
      if (map) map.push(from)
      const body = plain(code, map, from + 1)
      if (map) map.push(from + all.length - 1)
      html += shaded("&nbsp;" + body + "&nbsp;", colors.shade)
    } else if (bare) html += anchor(bare, plain(bare, map, from), colors)
    else if (link && (all[0] === "!" || !isFollowable(url))) {
      // The address of an image on the web is still a link.
      if (isFollowable(url)) used = all.indexOf("](") + 2
      html += plain(all.slice(0, used), map, from)
    } else if (link) {
      // A link can't hold another, so an address as the label stays plain.
      const label = link.includes("://")
        ? plain(link, map, from + 1)
        : inline(link, colors, map, from + 1)
      html += anchor(url, label, colors)
    } else if (bold || bold2)
      html += "<b>" + inline(bold || bold2, colors, map, from + 2) + "</b>"
    else if (strike)
      html += "<s>" + inline(strike, colors, map, from + 2) + "</s>"
    else
      html += "<i>" + inline(italic || italic2, colors, map, from + 1) + "</i>"
    before = all[used - 1]
    text = text.slice(match.index + used)
    at = from + used
  }
  return html + plain(text, map, at)
}

// Text.linkAt() gives the address back as it's written here, so it's encoded to
// keep it out of the way of the markup.
function anchor(url, html, colors) {
  const address = encodeURIComponent(url)
  return '<a href="' + address + '">' + colored(html, colors) + "</a>"
}

// The spaces around the code take the place of its backticks, so the text after
// it stays where it is in the source.
function shaded(html, shade) {
  return '<span style="background-color: ' + shade + '">' + html + "</span>"
}

function colored(html, colors) {
  return '<font color="' + colors.accent + '">' + html + "</font>"
}

const rulePattern = /^ {0,3}([-*_])( *\1){2,} *$/

function renderLine(line, colors, map) {
  let match
  if (rulePattern.test(line)) {
    if (map) for (let i = 0; i < 24; i++) map.push(Math.min(i, line.length))
    return "─".repeat(24)
  }
  if ((match = /^( {0,3}(#{1,6})\s+)(.*?)(\s+#+)?\s*$/.exec(line))) {
    // Font size 3 is the normal one, 4 is 1.2 times it and 5 is 1.5 times.
    const size = Math.max(3, 6 - match[2].length)
    const title =
      "<b>" + inline(match[3], colors, map, match[1].length) + "</b>"
    return '<font size="' + size + '">' + colored(title, colors) + "</font>"
  }

  if ((match = /^(\s*)[-*+]\s+\[([ xX])\]\s+/.exec(line))) {
    const done = match[2] !== " "
    const box = done ? "\u{F0135}" : "\u{F0131}"
    const start = marked(match, box, colors, map)
    const body = inline(
      line.slice(match[0].length),
      colors,
      map,
      match[0].length,
    )
    return start + (done ? "<s>" + body + "</s>" : body)
  }
  let prefix = ""
  let at = 0
  if ((match = /^(\s*)[-*+]\s+/.exec(line))) {
    prefix = marked(match, "•", colors, map)
    at = match[0].length
  }
  // A leading space would be dropped, so keep it as a fixed one.
  const lead = /^\s*/.exec(line.slice(at))[0]
  plain(lead, map, at)
  at += lead.length
  return prefix + indent(lead) + inline(line.slice(at), colors, map, at)
}

// The start of a list item, with a symbol in place of its mark.
function marked(match, symbol, colors, map) {
  const space = match[1]
  plain(space, map, 0)
  if (map) {
    for (let i = 0; i < symbol.length; i++) map.push(space.length)
    map.push(match[0].length - 1)
  }
  return indent(space) + colored(symbol, colors) + " "
}

// The column in the source of every character in a line's preview, and of the
// end of the line.
function seenColumns(line, isCode) {
  const map = []
  const marks = isCode ? "" : quoteMarks(line)
  if (isCode) plain(line, map, 0)
  else renderLine(line.slice(marks.length), { accent: "", shade: "" }, map)
  return map.map((column) => column + marks.length).concat(line.length)
}

// The marks a quoted line starts with, one ">" for each quote it's inside.
function quoteMarks(line) {
  const match = /^(?:\s*>)+\s?/.exec(line)
  return match ? match[0] : ""
}

// A bullet, or a number, letter or Roman numeral, and the box of a task.
const itemPattern =
  /^(\s*)(?:([-*+])|(\d{1,9}|[a-z]{1,7}|[A-Z]{1,7})([.)]))(\s+)(\[[ xX]\](?:\s+|$))?/

const romanTens = ["", "x", "xx", "xxx"]
const romanOnes = ["", "i", "ii", "iii", "iv", "v", "vi", "vii", "viii", "ix"]

function romanFor(value) {
  return value < 40
    ? romanTens[Math.floor(value / 10)] + romanOnes[value % 10]
    : ""
}

const romanValues = new Map()
for (let value = 1; value < 40; value++) romanValues.set(romanFor(value), value)

// The kind of label an ordered item has, "1", "a" or "i", and the number it
// stands for, or null if it's just a word. A letter that is also a Roman numeral
// is what the item before it is; the first of a list is Roman only for "i".
function orderOf(label, before) {
  if (/^\d/.test(label)) return { kind: "1", value: Number(label) }
  const lower = label.toLowerCase()
  const upper = label !== lower
  const letter = lower.length === 1 ? lower.charCodeAt(0) - 96 : 0
  const roman = romanValues.get(lower)
  const follows = before && before.upper === upper ? before.kind : ""
  const isRoman =
    roman && (!letter || (follows ? follows === "i" : lower === "i"))
  if (isRoman) return { kind: "i", upper: upper, value: roman }
  return letter ? { kind: "a", upper: upper, value: letter } : null
}

function labelFor(order) {
  if (order.kind === "1") return String(order.value)
  let label = romanFor(order.value)
  if (order.kind === "a")
    label = order.value <= 26 ? String.fromCharCode(96 + order.value) : ""
  return order.upper ? label.toUpperCase() : label
}

function listItem(line) {
  if (rulePattern.test(line)) return null
  const quote = quoteMarks(line)
  const match = itemPattern.exec(line.slice(quote.length))
  if (!match) return null
  const [all, space, bullet, label, dot, gap, box] = match
  if (label && !orderOf(label)) return null
  const mark = bullet || label + dot
  return {
    quote: quote,
    space: space,
    width: space.replace(/\t/g, "  ").length,
    bullet: bullet || "",
    label: label || "",
    dot: dot || "",
    box: box ? "[ ] " : "",
    mark: mark,
    length: quote.length + all.length,
    rest: line.slice(quote.length + space.length + mark.length),
  }
}

// The list or quote mark a line starts with, or null. `length` is how much of
// the line it takes, `next` starts the line after it, before renumber(), and
// `ended` is the line's start one level further out, or without its mark.
function lineMark(line) {
  const item = listItem(line)
  if (!item) {
    const quote = quoteMarks(line)
    if (!quote) return null
    return { length: quote.length, next: quote.replace(/\s*$/, " "), ended: "" }
  }
  const mark = item.mark + " " + item.box
  const outer = item.space.replace(/^(\t| {1,2})/, "")
  return {
    length: item.length,
    next: item.quote + item.space + mark,
    ended: item.quote + (item.space ? outer + mark : ""),
  }
}

// Whether a list goes on through a line: an item, or indented text.
function inList(line) {
  return line !== undefined && (/^\s+\S/.test(line) || !!listItem(line))
}

// Leaves the levels deeper than an item, and takes out and returns the last
// item at its own level, if there's one.
function levelBefore(levels, item) {
  if (levels.length && levels[0].quote !== item.quote) levels.length = 0
  while (levels.length && levels[levels.length - 1].width > item.width)
    levels.pop()
  const top = levels[levels.length - 1]
  return top && top.width === item.width ? levels.pop() : null
}

function sameOrder(one, other) {
  return (
    !!one &&
    !!one.order &&
    !!other.order &&
    one.dot === other.dot &&
    one.order.kind === other.order.kind &&
    one.order.upper === other.order.upper
  )
}

// Numbers the list around the lines from `first` to `last` again, after those
// were added or moved to another level: they take the kind of mark used at
// their level, or start at 1 if they're the first there. Changes `lines`, and
// returns false if there's no next label, as after "z".
function renumber(lines, first, last) {
  let start = first
  while (inList(lines[start - 1])) start--
  let levels = []
  // The last numbered level at each depth, for the next list nested as deep.
  let nested = {}
  for (let i = start; i <= last || inList(lines[i]); i++) {
    const item = listItem(lines[i])
    if (!item) {
      if (!inList(lines[i])) {
        levels = []
        nested = {}
      }
      continue
    }
    const before = levelBefore(levels, item)
    const depth = item.quote + item.width
    const moved = i >= first && i <= last
    const level = {
      quote: item.quote,
      width: item.width,
      bullet: item.bullet,
      dot: item.dot,
    }
    level.order = item.label
      ? orderOf(item.label, before && before.order)
      : null
    const like = before || (level.order && nested[depth])
    if (moved && like) {
      level.bullet = like.bullet
      level.dot = like.dot
      level.order = like.order && Object.assign({}, like.order)
    }
    if (level.order) nested[depth] = level
    if (level.order) {
      if (sameOrder(before, level)) level.order.value = before.order.value + 1
      else if (moved) level.order.value = 1
      const label = labelFor(level.order)
      if (!label && moved) return false
      if (label)
        lines[i] = item.quote + item.space + label + level.dot + item.rest
    } else {
      lines[i] = item.quote + item.space + level.bullet + item.rest
    }
    levels.push(level)
  }
  return true
}

// The first and last line of the lists that reach the lines from `first` to
// `last`, or those lines themselves.
function listsAround(lines, first, last) {
  while (inList(lines[first - 1])) first--
  while (inList(lines[last + 1])) last++
  return { first: first, last: last }
}

// The numbered items that count on from each other, in the lines of `range`:
// for each such run its line numbers, its items and the order of each.
// `orderAt(i)` is a line's order if it's already known, as "i" alone could be a
// letter or a numeral.
function numberedRuns(lines, range, orderAt) {
  const runs = []
  let levels = []
  for (let i = range.first; i <= range.last; i++) {
    const item = listItem(lines[i])
    if (!item) {
      if (!inList(lines[i])) levels = []
      continue
    }
    const before = levelBefore(levels, item)
    const level = { quote: item.quote, width: item.width, dot: item.dot }
    level.order = item.label
      ? orderAt(i) || orderOf(item.label, before && before.order)
      : null
    if (level.order) {
      level.run = sameOrder(before, level)
        ? before.run
        : { at: [], items: [], orders: [] }
      if (!level.run.at.length) runs.push(level.run)
      level.run.at.push(i)
      level.run.items.push(item)
      level.run.orders.push(level.order)
    }
    levels.push(level)
  }
  return runs
}

// Numbers the lists again after whole lines were removed, moved or copied.
// `origin` has the index in `old` each of `lines` came from, `isMoved(i)` tells
// the ones that were moved or copied, and only lists that reach the lines from
// `first` to `last` are changed. A list starts where it did, also without its
// first item, and one that was split keeps its numbers. Returns the new lines.
function renumberFrom(old, lines, origin, isMoved, first, last) {
  const range = listsAround(lines, first, last)
  const origins = origin.slice(range.first, range.last + 1)
  const before = listsAround(old, Math.min(...origins), Math.max(...origins))
  const stayed = new Set(origin.filter((from, i) => !isMoved(i)))
  const known = {}
  for (const run of numberedRuns(old, before, () => null)) {
    const top = run.at.find((i) => stayed.has(i))
    run.at.forEach((from, n) => {
      const order = run.orders[n]
      const start = from === top ? run.orders[0].value : order.value
      known[from] = { order: order, start: start }
    })
  }
  const orderAt = (i) => (known[origin[i]] ? known[origin[i]].order : null)
  const changed = lines.slice()
  for (const run of numberedRuns(lines, range, orderAt)) {
    const stays = run.at.find((i) => !isMoved(i) && known[origin[i]])
    const start =
      stays === undefined ? run.orders[0].value : known[origin[stays]].start
    run.at.forEach((i, n) => {
      const item = run.items[n]
      const label = labelFor(
        Object.assign({}, run.orders[n], { value: start + n }),
      )
      if (label)
        changed[i] = item.quote + item.space + label + item.dot + item.rest
    })
  }
  return changed
}

// The lines after another number, letter or numeral was typed in the empty item
// at `index`: it takes the place of the mark, and the items the item counts on
// with take the same kind. Null if it isn't one, or for a list too long for it.
function retypeList(lines, index) {
  const item = listItem(lines[index])
  if (!item || item.box) return null
  const typed = lines[index].slice(item.length) + " "
  const mark = listItem(typed)
  if (!mark || !mark.label || mark.length !== typed.length) return null
  if (mark.space || mark.quote) return null

  const changed = lines.slice()
  const run = numberedRuns(
    lines,
    listsAround(lines, index, index),
    () => null,
  ).find((run) => run.at.includes(index))
  const place = run ? run.at.indexOf(index) : 0
  if (!place) changed[index] = item.quote + item.space + typed
  if (!run) return changed

  // A letter that is also a numeral is the one that fits its place.
  const value = run.orders[0].value + place
  const upper = mark.label !== mark.label.toLowerCase()
  const order =
    ["a", "i"]
      .map((kind) => orderOf(mark.label, { kind: kind, upper: upper }))
      .find((order) => order.value === value) || orderOf(mark.label)
  const old = run.orders[0]
  const same = order.kind === old.kind && order.upper === old.upper
  if (place && same && mark.dot === item.dot) return null
  const start = place ? run.orders[0].value : order.value
  for (let n = 0; n < run.at.length; n++) {
    const label = labelFor(Object.assign({}, order, { value: start + n }))
    if (!label) return null
    const { quote, space, rest } = run.items[n]
    const text = run.at[n] === index ? " " : rest
    changed[run.at[n]] = quote + space + label + mark.dot + text
  }
  return changed
}

// Where a task line's box is: the index of the mark between its brackets, and
// the column of the preview's text the box is in. Null for any other line.
function taskBox(line) {
  const start = quoteMarks(line).length
  const match = /^(\s*)[-*+]\s+\[[ xX]\]\s+/.exec(line.slice(start))
  if (!match) return null
  return {
    mark: start + match[0].lastIndexOf("]") - 1,
    column: match[1].replace(/\t/g, "  ").length,
  }
}

function sourceLine(line) {
  const lead = /^\s*/.exec(line)[0]
  return indent(lead) + escapeHtml(line.slice(lead.length))
}

function indent(space) {
  return space.replace(/\t/g, "  ").replace(/ /g, "&nbsp;")
}

// The previews of the lines seen before, so a key press only renders the line it
// changed. Every version of a line being typed ends up here, so it's emptied
// when it grows too long.
let rendered = new Map()
let renderedColors = ""

const fencePattern = /^( {0,3})(`{3,}|~{3,})\s*([^`]*)$/

function closesFence(line, fence) {
  const mark = fencePattern.exec(line)
  return !!mark && mark[2].startsWith(fence) && !mark[3].trim()
}

// One preview per line: its HTML, how many quotes it's inside, for the bars
// drawn beside it, and whether it's part of a code block. The fences around a
// block are its empty edges, the first naming its language and the last line.
// A fence that is never closed is plain text, so starting one doesn't turn the
// rest of the note into code.
function render(lines, colors) {
  const key = colors.accent + colors.shade
  if (key !== renderedColors || rendered.size > lines.length + 2000)
    rendered = new Map()
  renderedColors = key
  const previews = []
  // Fences already found to have no end below, not to search for again.
  const unclosed = new Set()
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]
    const mark = fencePattern.exec(line)
    if (mark && !unclosed.has(mark[2])) {
      let end = i + 1
      while (end < lines.length && !closesFence(lines[end], mark[2])) end++
      if (end < lines.length) {
        previews.push({
          html: "",
          quote: 0,
          code: true,
          language: mark[3].trim(),
          end: end,
        })
        while (++i < end) {
          // No line has a line break, so this can't be mixed up with one.
          const name = "\n" + lines[i]
          let preview = rendered.get(name)
          if (!preview) {
            preview = { html: sourceLine(lines[i]), quote: 0, code: true }
            rendered.set(name, preview)
          }
          previews.push(preview)
        }
        previews.push({ html: "", quote: 0, code: true })
        continue
      }
      unclosed.add(mark[2])
    }
    let preview = rendered.get(line)
    if (!preview) {
      const marks = quoteMarks(line)
      const html = renderLine(line.slice(marks.length), colors)
      preview = {
        html: html,
        quote: marks.split(">").length - 1,
        code: false,
      }
      rendered.set(line, preview)
    }
    previews.push(preview)
  }
  return previews
}

// The fence that would close the code block a line opens, or "" if the line
// doesn't open one or the block is closed already. Reaching another opening
// fence means the one that follows belongs to that block.
function missingFence(lines, index) {
  let fence = ""
  for (let i = 0; i < lines.length; i++) {
    const mark = fencePattern.exec(lines[i])
    if (!mark) continue
    if (!fence) {
      if (i > index) return ""
      fence = mark[2]
      if (i === index) index = -1
    } else if (mark[2].startsWith(fence)) {
      if (!mark[3].trim()) {
        if (index < 0) return ""
        fence = ""
      } else if (index < 0) break
    }
  }
  if (index >= 0 || !fence) return ""
  return fence
}
