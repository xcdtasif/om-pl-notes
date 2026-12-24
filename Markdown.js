// Turns one line of Markdown into the small HTML subset Text.StyledText draws,
// plus shaded spans for inline code, which take Text.RichText.
// `colors` holds the accent and the shade behind code.
// Everything from the note is escaped, and images are shown as their label, so
// a note can't add markup of its own or load anything.

function escapeHtml(text) {
  return text
    .replace(/&/g, "&amp;")
    .replace(/</g, "&lt;")
    .replace(/>/g, "&gt;")
    .replace(/"/g, "&quot;")
    .replace(/\t/g, "&nbsp;&nbsp;")
    .replace(/ {2,}/g, (run) => "&nbsp;".repeat(run.length))
}

// Alternatives in order: escape, code, image or link, wiki link, bold,
// strikethrough, italic. Qt's JavaScript has no lookbehind, so inline() checks
// what comes before an underscore.
const inlinePattern =
  /\\([\\`*_~[\]#>-])|`([^`]+)`|!?\[([^\]]+)\]\(([^()\s]*(?:\([^()\s]*\)[^()\s]*)*)\)|\[\[([^\]]+)\]\]|\*\*(?=\S)(.+?)\*\*(?!\*)|__(?=\S)(.+?)__(?!\w)|~~(?=\S)(.+?)~~|\*(?=[^\s*])([^*]+)\*|_(?=[^\s_])([^_]+)_(?!\w)|(https?:\/\/(?:\([^\s()<>]*\)|[^\s()<>])*(?:\([^\s()<>]*\)|[^\s()<>.,;:!?'"*_~\]]))/

// Only web and mail addresses are followed, so a note can't open a local file
// or start a program.
function isFollowable(url) {
  return /^(https?:\/\/|mailto:)[^\s]+$/i.test(url)
}

// The address of the link at a column of a line of source, or "".
function linkAt(line, column) {
  let start = 0
  let match
  while ((match = inlinePattern.exec(line.slice(start)))) {
    const from = start + match.index
    const end = from + match[0].length
    if (from > column) return ""
    const url = match[4] || match[11] || ""
    if (column < end && isFollowable(url)) return url
    // Look inside bold and the like, which can hold a link of its own.
    start = column < end && !url ? from + 1 : end
  }
  return ""
}

function inline(text, colors) {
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
      wiki,
      bold,
      bold2,
      strike,
      italic,
      italic2,
      bare,
    ] = match
    html += escapeHtml(text.slice(0, match.index))
    if (match.index > 0) before = text[match.index - 1]
    // Underscores inside a word are part of it, as in snake_case.
    if (all[0] === "_" && /\w/.test(before)) {
      const run = /^_+/.exec(all)[0]
      html += run
      before = "_"
      text = text.slice(match.index + run.length)
      continue
    }
    before = all[all.length - 1]
    if (escaped) html += escapeHtml(escaped)
    else if (code)
      html += shaded("&nbsp;" + escapeHtml(code) + "&nbsp;", colors.shade)
    else if (bare) html += anchor(bare, escapeHtml(bare), colors)
    else if (link && isFollowable(url))
      // A link can't hold another, so an address as the label stays plain.
      html += anchor(
        url,
        link.includes("://") ? escapeHtml(link) : inline(link, colors),
        colors,
      )
    else if (link)
      html += colored("<u>" + inline(link, colors) + "</u>", colors)
    else if (wiki) html += colored("<u>" + escapeHtml(wiki) + "</u>", colors)
    else if (bold || bold2)
      html += "<b>" + inline(bold || bold2, colors) + "</b>"
    else if (strike) html += "<s>" + inline(strike, colors) + "</s>"
    else html += "<i>" + inline(italic || italic2, colors) + "</i>"
    text = text.slice(match.index + all.length)
  }
  return html + escapeHtml(text)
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

function renderLine(line, colors) {
  let match
  if (/^ {0,3}([-*_])( *\1){2,} *$/.test(line)) return "─".repeat(24)
  if ((match = /^ {0,3}(#{1,6})\s+(.*?)(\s+#+)?\s*$/.exec(line))) {
    // Font size 3 is the normal one, 4 is 1.2 times it and 5 is 1.5 times.
    const size = Math.max(3, 6 - match[1].length)
    const title = "<b>" + inline(match[2], colors) + "</b>"
    return '<font size="' + size + '">' + colored(title, colors) + "</font>"
  }

  if ((match = /^(\s*)[-*+]\s+\[([ xX])\]\s+/.exec(line))) {
    const done = match[2] !== " "
    const box = colored(done ? "\u{F0135}" : "\u{F0131}", colors)
    const body = inline(line.slice(match[0].length), colors)
    return indent(match[1]) + box + " " + (done ? "<s>" + body + "</s>" : body)
  }
  let prefix = ""
  let rest = line
  if ((match = /^(\s*)[-*+]\s+/.exec(rest))) {
    prefix = indent(match[1]) + colored("•", colors) + " "
    rest = rest.slice(match[0].length)
  }
  // A leading space would be dropped, so keep it as a fixed one.
  const lead = /^\s*/.exec(rest)[0]
  return prefix + indent(lead) + inline(rest.slice(lead.length), colors)
}

// The marks a quoted line starts with, one ">" for each quote it's inside.
function quoteMarks(line) {
  const match = /^(?:\s*>)+\s?/.exec(line)
  return match ? match[0] : ""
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

// The previews from the last render, so a key press only renders the line it
// changed.
let rendered = new Map()
let renderedColors = ""

const fencePattern = /^( {0,3})(`{3,}|~{3,})\s*([^`]*)$/

function closesFence(line, fence) {
  const mark = fencePattern.exec(line)
  return !!mark && mark[2].startsWith(fence) && !mark[3].trim()
}

// One preview per line: its HTML, how many quotes it's inside, for the bars
// drawn beside it, and whether it's part of a code block. The
// fences around a block are its empty edges, the first naming its language.
// A fence that is never closed is plain text, so starting one doesn't turn the
// rest of the note into code.
function render(lines, colors) {
  const key = colors.accent + colors.shade
  const known = key === renderedColors ? rendered : new Map()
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
        })
        while (++i < end)
          previews.push({ html: sourceLine(lines[i]), quote: 0, code: true })
        previews.push({ html: "", quote: 0, code: true })
        continue
      }
      unclosed.add(mark[2])
    }
    let preview = known.get(line)
    if (!preview) {
      const marks = quoteMarks(line)
      const html = renderLine(line.slice(marks.length), colors)
      preview = { html: html, quote: marks.split(">").length - 1, code: false }
    }
    rendered.set(line, preview)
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
