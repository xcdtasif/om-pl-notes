pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Commons
import qs.Commons as Commons
import "Markdown.js" as Markdown

// The text area, with line numbers, a Markdown preview of every line but the
// one being edited, and keys for editing whole lines.
TextArea {
  id: root

  textFormat: TextEdit.PlainText
  wrapMode: TextEdit.Wrap
  selectByMouse: true
  // A match stays selected while the keyboard is in the find box.
  persistentSelection: true
  background: null
  padding: Style.space(4)
  leftPadding: gutter + numberGap
  placeholderTextColor: Qt.alpha(Commons.Color.popups.text, 0.5)
  color: Commons.Color.popups.text
  selectionColor: Style.selectionFillFor(Commons.Color.popups.text, Commons.Color.accent)
  selectedTextColor: Commons.Color.popups.text
  font.family: Style.font.family
  font.pixelSize: Style.font.body
  tabStopDistance: cell * 2
  // Blinks slower than the default cursor, 0.6 seconds on and 0.6 off, and
  // starts over when it moves so it can be seen while typing.
  cursorDelegate: Item {
    id: cursor
    property bool lit: true

    // Qt leaves the cursor behind when the text moves sideways because the line
    // numbers gained or lost a digit, so make up the difference.
    Rectangle {
      x: {
        var movedBy = [root.leftPadding, root.cursorRectangle]
        return root.positionToRectangle(root.cursorPosition).x - cursor.x
      }
      visible: root.cursorVisible && cursor.lit
      width: 1
      height: cursor.height
      color: root.color
    }

    Timer {
      id: blink
      interval: 600
      repeat: true
      running: root.cursorVisible
      onRunningChanged: cursor.lit = true
      onTriggered: cursor.lit = !cursor.lit
    }

    Connections {
      target: root
      function onCursorPositionChanged() {
        cursor.lit = true
        if (blink.running) blink.restart()
      }
    }
  }

  readonly property string indent: "  "

  // Shown for a moment after a click copied some code.
  property string copiedText: "Copied"

  signal linkFollowed(string url)

  FontMetrics { id: metrics; font: root.font }
  FontMetrics { id: captionMetrics; font.family: Style.font.family; font.pixelSize: Style.font.caption }

  // --- layout --------------------------------------------------------------
  //
  // The text area holds the plain source of the whole note, but only the lines
  // the selection touches are seen as it draws them. Every other line is
  // covered by a preview with a height of its own, so a line has two places:
  // where the text area has it (nativeTops) and where it is seen (seenTops,
  // measured from the top of the note). The text area is moved up by `shift`,
  // which brings its source lines to where they are seen.

  required property Flickable flickable
  readonly property var lines: text.split("\n")
  readonly property var previews: Markdown.render(lines, {
    accent: String(Commons.Color.accent),
    shade: String(Qt.tint(Qt.alpha(Commons.Color.popups.background, 1), shade))
  })
  readonly property color shade: Qt.alpha(Commons.Color.popups.text, 0.1)
  readonly property int firstSourceLine: lineCountOf(text.slice(0, selectionStart)) - 1
  readonly property int lastSourceLine: lineCountOf(text.slice(0, selectionEnd)) - 1
  readonly property real numberGap: Style.space(12)
  readonly property real gutter: cell * String(lines.length).length
  readonly property real textWidth: width - leftPadding - rightPadding

  // Both lists end with the bottom of the last line.
  readonly property var nativeTops: {
    var layout = [width, contentHeight, leftPadding, font.pixelSize]
    var tops = []
    var at = 0
    const end = length
    for (const line of lines) {
      // The text can be a change ahead of `lines` for a moment.
      tops.push(positionToRectangle(Math.min(at, end)).y)
      at += line.length + 1
    }
    tops.push(topPadding + contentHeight)
    tops.settled = at - 1 === end
    return tops
  }
  property var seenTops: [0, 0]
  readonly property real seenHeight: seenTops[seenTops.length - 1] + bottomPadding
  readonly property real shift: (nativeTops[firstSourceLine] || 0) - (seenTops[firstSourceLine] || 0)

  y: -shift
  width: flickable.width
  height: implicitHeight

  readonly property var layoutInputs: [nativeTops, previews, firstSourceLine, lastSourceLine, textWidth, font]
  onLayoutInputsChanged: placeLines()
  onCursorRectangleChanged: Qt.callLater(showCursor)

  // Not a binding, since measuring a preview changes `ruler`. This runs for
  // every line on each key press, and reading a property is slow next to
  // reading a variable, so the loop only reads variables.
  function placeLines() {
    const native = nativeTops, shown = previews
    const first = firstSourceLine, last = lastSourceLine
    const count = lines.length
    // While the text changes, these are updated one after the other. Placing
    // lines in between can make the note too short for a moment, and the view
    // would scroll up for it.
    if (!native.settled || native.length !== count + 1 || shown.length !== count) return
    const oneRow = metrics.height * 1.5
    // A preview keeps its height for as long as the text is laid out like this.
    const layout = textWidth + " " + font
    var tops = []
    var top = topPadding
    for (let line = 0; line < count; line++) {
      tops.push(top)
      const height = (native[line + 1] - native[line]) || 0
      const preview = shown[line]
      if (!preview || !preview.html || (line >= first && line <= last)) {
        top += height
      } else if (!preview.quote && !preview.code && height < oneRow && preview.html.indexOf("<") < 0) {
        // A plain line on a single row is as tall as its source.
        top += height
      } else {
        if (preview.layout !== layout) {
          ruler.preview = preview
          ruler.text = preview.html
          preview.height = ruler.contentHeight
          preview.layout = layout
        }
        top += preview.height
      }
    }
    tops.push(top)
    seenTops = tops
  }

  // The width of a character. advanceWidth() is a call, which a binding doesn't
  // follow, so read the font for it to be measured again when that changes.
  readonly property real cell: {
    var measured = metrics.font
    return metrics.advanceWidth("0")
  }
  // Up to the last whole character that fits, where a full row of text ends.
  readonly property real shadeWidth: Math.floor(textWidth / cell) * cell

  // The baseline that puts a code block's language halfway between the top of
  // the shade and the tall letters of the first line of code.
  readonly property real languageBaseline: {
    var codeTop = metrics.height + metrics.ascent + metrics.tightBoundingRect("l").y
    return Math.round((codeTop + captionMetrics.tightBoundingRect("l").height) / 2)
  }

  // How far a line's preview starts from the left edge: code sits a character
  // inside its shade, and a quote right after the character its last bar takes.
  // Bars are two characters apart.
  function insetOf(preview) {
    if (preview.code) return cell
    return preview.quote ? (preview.quote * 2 - 1) * cell : 0
  }

  component PreviewText: Text {
    property var preview: ({ quote: 0, code: false })
    readonly property real inset: root.insetOf(preview)
    x: root.leftPadding + inset
    width: root.textWidth - inset - (preview.code ? root.cell : 0)
    // Only rich text can shade inline code, and it costs more to lay out.
    textFormat: text.indexOf("<span") >= 0 ? Text.RichText : Text.StyledText
    wrapMode: Text.Wrap
    color: root.color
    font: root.font
  }

  PreviewText { id: ruler; visible: false }

  // Finds the character at a point in a preview, which Text can't.
  TextEdit {
    id: probe
    visible: false
    readOnly: true
    textFormat: TextEdit.RichText
    wrapMode: TextEdit.Wrap
    font: root.font
  }

  // Puts a line's preview in the probe, and returns where the point is in it.
  function probeAt(line, x, height) {
    var preview = previews[line]
    ruler.preview = preview
    probe.width = ruler.width
    probe.text = preview.html
    return Qt.point(x - ruler.x, height - seenTops[line])
  }

  function isPreviewed(line) {
    return line < firstSourceLine || line > lastSourceLine
  }

  function lineCountOf(text) { return text.split("\n").length }

  // The line seen at a height in the note.
  function lineAt(height) {
    // The tops can still have a line that was just deleted.
    var low = 0, high = Math.min(seenTops.length - 2, lines.length - 1)
    while (low < high) {
      const middle = Math.ceil((low + high) / 2)
      if (seenTops[middle] <= height) low = middle
      else high = middle - 1
    }
    return low
  }

  // The text position seen at a point in the note.
  function positionSeenAt(x, height) {
    var line = lineAt(height)
    var top = nativeTops[line], bottom = nativeTops[line + 1]
    if (isPreviewed(line) && previews[line] && previews[line].html) {
      const point = probeAt(line, x, height)
      const seen = probe.positionAt(point.x, point.y)
      const columns = Markdown.seenColumns(lines[line], previews[line].code)
      return positionIn(lines, line, seen < probe.length ? columns[seen] : lines[line].length)
    }
    return positionAt(x, Math.max(top, Math.min(top + height - seenTops[line], bottom - 1)))
  }

  // The inline code seen at a point, or "".
  function codeSeenAt(x, height) {
    var line = lineAt(height)
    if (height >= seenHeight) return ""
    if (!isPreviewed(line)) {
      const position = positionSeenAt(x, height)
      return previews[line].code ? "" : Markdown.codeAt(lines[line], position - lineStart(position))
    }
    if (!previews[line] || previews[line].html.indexOf("<span") < 0) return ""
    var point = probeAt(line, x, height)
    var seen = probe.positionAt(point.x, point.y)
    if (seen > 0 && probe.positionToRectangle(seen).x > point.x) seen--
    // Past the end of a row there's no character at the point.
    var place = probe.positionToRectangle(seen)
    if (seen >= probe.length || point.x < place.x || point.x > place.x + cell * 1.5 || point.y > place.y + place.height) return ""
    return Markdown.codeAt(lines[line], Markdown.seenColumns(lines[line], false)[seen])
  }

  // The code of the block whose language or copy icon is seen at a point, or "".
  function blockSeenAt(x, height) {
    var line = lineAt(height)
    var row = rows.itemAt(line % rows.count)
    if (!isPreviewed(line) || !previews[line] || !previews[line].end || !row || row.line !== line) return ""
    var label = row.languageLabel
    if (x < label.x - cell || x > label.x + label.width + cell) return ""
    return lines.slice(line + 1, previews[line].end).join("\n")
  }

  // The position of the mark of the task whose box is seen at a point, or -1.
  function taskMarkAt(x, height) {
    var line = lineAt(height)
    if (!isPreviewed(line)) return -1
    // The preview has a box only if it's a task, and not in a code block.
    if (!/[\u{F0131}\u{F0135}]/u.test(previews[line] ? previews[line].html : "")) return -1
    var box = Markdown.taskBox(lines[line])
    if (!box || height > seenTops[line] + metrics.height) return -1
    var left = leftPadding + insetOf(previews[line]) + box.column * cell
    if (x < left - cell / 2 || x > left + cell * 2) return -1
    return lines.slice(0, line).join("\n").length + (line > 0 ? 1 : 0) + box.mark
  }

  // The address of the link seen at a point, or "".
  function linkSeenAt(x, height) {
    var line = lineAt(height)
    if (height >= seenHeight) return ""
    if (isPreviewed(line)) {
      const row = rows.itemAt(line % rows.count)
      return row && row.line === line ? decodeURIComponent(row.previewText.linkAt(x - row.previewText.x, height - seenTops[line])) : ""
    }
    var position = positionSeenAt(x, height)
    return Markdown.linkAt(lines[line], position - lineStart(position))
  }

  function scrollTo(position) {
    flickable.contentY = Math.max(0, Math.min(position, flickable.contentHeight - flickable.height))
  }

  // Follows the cursor when it moves, not when the text around it changes, so
  // ticking a task doesn't scroll away from it.
  property int shownPosition: -1

  function showCursor() {
    if (cursorPosition === shownPosition) return
    shownPosition = cursorPosition
    var top = y + cursorRectangle.y
    var bottom = top + cursorRectangle.height
    if (top - topPadding < flickable.contentY) scrollTo(top - topPadding)
    else if (bottom + bottomPadding > flickable.contentY + flickable.height)
      scrollTo(bottom + bottomPadding - flickable.height)
  }

  // Where the text has `query`, ignoring case, as { start, end } positions.
  function matchesOf(query) {
    var found = []
    if (!query) return found
    const pattern = new RegExp(query.replace(/[.*+?^${}()|[\]\\]/g, "\\$&"), "gi")
    const source = text
    for (let match; (match = pattern.exec(source));) found.push({ start: match.index, end: pattern.lastIndex })
    return found
  }

  // Selects a match and brings it into view, also when it was selected already.
  function showMatch(match) {
    select(match.start, match.end)
    shownPosition = -1
    Qt.callLater(showCursor)
  }

  // Only the lines on screen have a number and a preview. Each item keeps its
  // line while that stays on screen, so scrolling by a line redraws one.
  Repeater {
    id: rows
    readonly property int firstLine: root.lineAt(root.flickable.contentY)
    model: Math.ceil(root.flickable.height / metrics.height) + 2

    Item {
      id: row
      required property int index
      readonly property int line: rows.firstLine + (((index - rows.firstLine) % rows.count) + rows.count) % rows.count
      readonly property real seenTop: root.seenTops[line] || 0
      readonly property var preview: root.previews[line] || { html: "", quote: 0, code: false }
      readonly property alias previewText: previewText
      readonly property alias languageLabel: languageLabel
      readonly property bool previewed: root.isPreviewed(line)

      visible: line < root.lines.length
      y: seenTop + root.shift
      width: root.width
      height: visible ? (root.seenTops[line + 1] || seenTop) - seenTop : 0

      Text {
        width: root.gutter
        // Level with a taller heading, but on the first row of a wrapped line.
        height: row.height < metrics.height * 1.9 ? row.height : metrics.height
        horizontalAlignment: Text.AlignRight
        verticalAlignment: Text.AlignVCenter
        textFormat: Text.PlainText
        text: row.line + 1
        color: root.color
        opacity: 0.4
        font: root.font
      }

      Rectangle {
        visible: row.previewed
        x: root.leftPadding
        width: root.textWidth
        height: row.height
        color: Qt.alpha(Commons.Color.popups.background, 1)
      }

      // The shade behind a code block, under the source as well.
      Rectangle {
        visible: row.preview.code
        x: root.leftPadding
        width: root.shadeWidth
        height: row.height
        color: root.shade
      }

      // A bar for each quote the line is inside, down all of its rows.
      Repeater {
        model: row.previewed ? row.preview.quote : 0
        Rectangle {
          required property int index
          x: root.leftPadding + index * 2 * root.cell
          width: Style.space(2)
          height: row.height
          color: Commons.Color.accent
        }
      }

      // The language of a code block, in the corner so it doesn't read as code,
      // or a copy icon. Clicking it copies the block.
      Text {
        id: languageLabel
        visible: row.previewed && text !== ""
        x: root.leftPadding + root.shadeWidth - root.cell - width
        y: root.languageBaseline - baselineOffset
        textFormat: Text.PlainText
        text: row.preview.language || (row.preview.end > row.line + 1 ? "\u{F018F}" : "")
        color: root.color
        opacity: 0.5
        font: captionMetrics.font
      }

      PreviewText {
        id: previewText
        preview: row.preview
        text: row.visible && row.previewed ? row.preview.html : ""
      }
    }
  }

  // Cover what the text area draws above the first line and below the last.
  Rectangle {
    x: root.leftPadding
    y: root.shift
    width: root.textWidth
    height: root.topPadding
    visible: root.firstSourceLine > 0
    color: Qt.alpha(Commons.Color.popups.background, 1)
  }

  Rectangle {
    x: root.leftPadding
    y: root.seenHeight - root.bottomPadding + root.shift
    width: root.textWidth
    height: Math.max(0, root.height - y)
    visible: root.lastSourceLine < root.lines.length - 1
    color: Qt.alpha(Commons.Color.popups.background, 1)
  }

  // Clicks and drags go by where lines are seen. The area spans the view, so
  // its y is a height in the note.
  MouseArea {
    y: root.shift
    width: root.width
    height: Math.max(root.flickable.height, root.seenHeight)
    acceptedButtons: Qt.LeftButton | Qt.MiddleButton
    hoverEnabled: true
    property bool controlHeld: false
    property bool overCode: false
    property bool overBlock: false
    // Ticking a box takes it away for a moment, so the press keeps the hand.
    cursorShape: from < 0 || overBlock || (controlHeld && overCode) || root.taskMarkAt(mouseX, mouseY) >= 0 || (controlHeld && root.linkSeenAt(mouseX, mouseY))
      ? Qt.PointingHandCursor : Qt.IBeamCursor
    preventStealing: true
    property int from: 0   // where a drag started, or -1 for a press on a box, a link or a block's label

    onPressed: function(mouse) {
      root.forceActiveFocus()
      var url = mouse.button === Qt.LeftButton && mouse.modifiers === Qt.ControlModifier ? root.linkSeenAt(mouse.x, mouse.y) : ""
      if (url) {
        from = -1
        root.linkFollowed(url)
        return
      }
      var code = mouse.button !== Qt.LeftButton ? ""
        : mouse.modifiers === Qt.ControlModifier ? root.codeSeenAt(mouse.x, mouse.y)
        : mouse.modifiers === Qt.NoModifier ? root.blockSeenAt(mouse.x, mouse.y) : ""
      if (code) {
        from = -1
        copyCode(code, mouse.x, mouse.y)
        return
      }
      var line = root.lineAt(mouse.y)
      var mark = mouse.button === Qt.LeftButton && mouse.modifiers === Qt.NoModifier ? root.taskMarkAt(mouse.x, mouse.y) : -1
      if (mark >= 0) {
        from = -1
        root.replace(mark, mark + 1, root.text[mark] === " " ? "x" : " ", root.anchor(), root.cursorPosition)
        return
      }
      var position = root.positionSeenAt(mouse.x, mouse.y)
      var seenAt = root.seenTops[line] - root.flickable.contentY
      from = mouse.modifiers & Qt.ShiftModifier ? root.anchor() : position
      root.select(from, position)
      // The line left behind may change height; keep the pressed one in place.
      root.scrollTo(root.seenTops[line] - seenAt)
      // The text area pastes the primary selection, now that the line is its own.
      if (mouse.button === Qt.MiddleButton) mouse.accepted = false
    }
    onPositionChanged: function(mouse) {
      controlHeld = !!(mouse.modifiers & Qt.ControlModifier)
      if (pressed && from >= 0) root.select(from, root.positionSeenAt(mouse.x, mouse.y))
      if (pressed) return
      overCode = root.codeSeenAt(mouse.x, mouse.y) !== ""
      overBlock = root.blockSeenAt(mouse.x, mouse.y) !== ""
    }
    onReleased: from = Math.max(0, from)
    onCanceled: from = Math.max(0, from)
    onDoubleClicked: if (from >= 0) root.selectWord()

    function copyCode(text, x, y) {
      Quickshell.clipboardText = text
      copied.x = Math.max(root.leftPadding, Math.min(x - copied.width / 2, root.leftPadding + root.textWidth - copied.width))
      copied.y = y - copied.height * 1.5
      if (copied.y < root.flickable.contentY) copied.y = y + copied.height
      copiedTimer.restart()
    }

    Rectangle {
      id: copied
      visible: copiedTimer.running
      width: copiedLabel.implicitWidth + root.cell * 2
      height: copiedLabel.implicitHeight + Style.space(6)
      color: Qt.alpha(Commons.Color.popups.background, 1)
      border.width: 1
      border.color: Qt.alpha(Commons.Color.popups.text, 0.4)

      Text {
        id: copiedLabel
        anchors.centerIn: parent
        textFormat: Text.PlainText
        text: root.copiedText
        color: root.color
        font: captionMetrics.font
      }

      Timer { id: copiedTimer; interval: 1000 }
    }
  }

  // --- editing -------------------------------------------------------------

  function lineStart(position) {
    return position > 0 ? text.lastIndexOf("\n", position - 1) + 1 : 0
  }

  function lineEnd(position) {
    var end = text.indexOf("\n", position)
    return end < 0 ? length : end
  }

  // The whole lines the selection touches. One that ends at the start of a
  // line doesn't take that line in.
  function selectedLines() {
    var last = selectionEnd > selectionStart && text[selectionEnd - 1] === "\n" ? selectionEnd - 1 : selectionEnd
    return { start: lineStart(selectionStart), end: lineEnd(last) }
  }

  // The selection's fixed end, opposite the cursor.
  function anchor() {
    return cursorPosition === selectionStart ? selectionEnd : selectionStart
  }

  // Qt records the insert and the remove as two undo steps and has no way to
  // group them, so remember the text between the two, for undo and redo to pass
  // over, and the selection on either side, which Qt doesn't restore.
  property var halfway: []

  function replace(start, end, replacement, newAnchor, newCursor) {
    var before = [anchor(), cursorPosition]
    var scrolled = flickable.contentY
    insert(start, replacement)
    halfway = halfway.slice(-99).concat({ text: text, before: before, after: [newAnchor, newCursor] })
    remove(start + replacement.length, end + replacement.length)
    select(newAnchor, newCursor)
    // The note may have been shorter before the selection was back.
    scrollTo(scrolled)
  }

  function editHalfway() {
    var now = text
    return halfway.filter(function(edit) { return edit.text === now }).pop()
  }

  function undoEdit() {
    undo()
    var edit = editHalfway()
    if (!edit) return
    undo()
    select(...edit.before)
  }

  function redoEdit() {
    redo()
    var edit = editHalfway()
    if (!edit) return
    redo()
    select(...edit.after)
  }

  // The first and last selected line.
  function selectedRange() {
    var range = selectedLines()
    return { first: lineCountOf(text.slice(0, range.start)) - 1,
             last: lineCountOf(text.slice(0, range.end)) - 1 }
  }

  // The lines, with those in code blocks empty, as they hold no lists.
  function linesOutsideCode() {
    var shown = previews
    return lines.map(function(line, i) { return shown[i].code ? "" : line })
  }

  // Changes the text to `changed` with its lists numbered again. The two
  // positions are given as a line of `changed` and a column in it.
  function setLinesNumbered(changed, origin, isMoved, first, last, from, to) {
    var old = linesOutsideCode(), source = lines
    var open = changed.map(function(line, i) { return old[origin[i]] === source[origin[i]] ? line : "" })
    var numbered = Markdown.renumberFrom(old, open, origin, isMoved, first, last)
    var result = changed.map(function(line, i) { return numbered[i] === open[i] ? line : numbered[i] })
    var place = function(spot) {
      if (spot.line >= result.length) return result.join("\n").length
      const grown = result[spot.line].length - changed[spot.line].length
      return positionIn(result, spot.line, spot.column ? Math.max(0, spot.column + grown) : 0)
    }
    setLines(result, place(from), place(to))
  }

  function spotOf(position) {
    return { line: lineCountOf(text.slice(0, position)) - 1, column: position - lineStart(position) }
  }

  function moveLines(direction) {
    var range = selectedRange(), first = range.first, last = range.last
    if (direction < 0 ? first === 0 : last === lines.length - 1) return
    var changed = lines.slice()
    var origin = changed.map(function(line, i) { return i })
    for (const list of [changed, origin]) list.splice(first + direction, 0, ...list.splice(first, last - first + 1))
    var from = spotOf(anchor()), to = spotOf(cursorPosition)
    from.line += direction
    to.line += direction
    setLinesNumbered(changed, origin, function(i) { return i >= first + direction && i <= last + direction },
                     Math.min(first, first + direction), Math.max(last, last + direction), from, to)
  }

  function copyLines(direction) {
    var range = selectedRange(), first = range.first, last = range.last
    var count = last - first + 1
    var changed = lines.slice()
    var origin = changed.map(function(line, i) { return i })
    for (const list of [changed, origin]) list.splice(last + 1, 0, ...list.slice(first, last + 1))
    var from = spotOf(anchor()), to = spotOf(cursorPosition)
    if (direction > 0) { from.line += count; to.line += count }
    setLinesNumbered(changed, origin, function(i) { return i > last && i <= last + count }, first, last + count, from, to)
  }

  // Removes text that may reach over several lines.
  function removeText(start, end) {
    var top = spotOf(start), bottom = spotOf(end)
    if (top.line === bottom.line) { remove(start, end); return }
    var changed = lines.slice()
    var origin = changed.map(function(line, i) { return i })
    var count = bottom.line - top.line + 1
    changed.splice(top.line, count, lines[top.line].slice(0, top.column) + lines[bottom.line].slice(bottom.column))
    origin.splice(top.line, count, top.column ? top.line : bottom.line)
    setLinesNumbered(changed, origin, function() { return false }, top.line, top.line, top, top)
  }

  function deleteLines() {
    var lines = selectedLines()
    if (lines.end < length) removeText(lines.start, lines.end + 1)
    else removeText(Math.max(0, lines.start - 1), lines.end)
  }

  // Backspace and Delete, where they take out a line break.
  function removeBreak(direction) {
    var start = selectionStart, end = selectionEnd
    if (start === end && direction < 0) start = Math.max(0, start - 1)
    else if (start === end) end = Math.min(length, end + 1)
    if (text.slice(start, end).indexOf("\n") < 0) return false
    removeText(start, end)
    return true
  }

  function insertLine(direction) {
    var lines = selectedLines()
    var at = direction > 0 ? lines.end : lines.start
    insert(at, "\n")
    cursorPosition = direction > 0 ? at + 1 : at
  }

  function selectLines() {
    var lines = selectedLines()
    select(lines.start, Math.min(lines.end + 1, length))
  }

  // Changes the text to these lines, as one step to undo.
  function setLines(changed, newAnchor, newCursor) {
    var old = text, now = changed.join("\n")
    if (old === now) { select(newAnchor, newCursor); return }
    var start = 0, end = old.length, tail = now.length
    while (start < end && start < tail && old[start] === now[start]) start++
    while (end > start && tail > start && old[end - 1] === now[tail - 1]) { end--; tail-- }
    // Qt joins inserts next to each other into one undo step, but not replaces.
    if (start === end && end < old.length) { end++; tail++ }
    else if (start === end && start > 0) start--
    if (start < end && start < tail) {
      replace(start, end, now.slice(start, tail), newAnchor, newCursor)
      return
    }
    if (start < end) remove(start, end)
    else insert(start, now.slice(start, tail))
    select(newAnchor, newCursor)
  }

  function positionIn(lines, line, column) {
    return lines.slice(0, line).join("\n").length + (line > 0 ? 1 : 0) + column
  }

  function indentLines(direction) {
    var range = selectedLines()
    var first = selectedRange().first, last = selectedRange().last
    var changed = lines.slice()
    for (let line = first; line <= last; line++) {
      if (direction < 0) changed[line] = changed[line].replace(/^(\t| {1,2})/, "")
      else if (changed[line]) changed[line] = indent + changed[line]
    }
    if (changed.join("\n") === text) return
    if (!previews[first].code) Markdown.renumber(changed, first, last)
    if (selectionStart === selectionEnd) {
      const column = Math.max(0, cursorPosition - range.end + changed[first].length)
      const cursor = positionIn(changed, first, column)
      setLines(changed, cursor, cursor)
    } else {
      setLines(changed, positionIn(changed, first, 0), positionIn(changed, last, changed[last].length))
    }
  }

  // With nothing selected, copy and cut take the whole line.
  function copyOrCut(cutting) {
    var selected = selectionStart !== selectionEnd
    var cursor = cursorPosition
    if (!selected) selectLines()
    copy()
    if (cutting) removeText(selectionStart, selectionEnd)
    else if (!selected) select(cursor, cursor)
  }

  // Typing an opening mark over a selection puts it in a pair and keeps it
  // selected, so a second * makes it bold. With nothing selected, brackets,
  // double quotes and backticks close themselves.
  readonly property var pairs: ({ "(": ")", "[": "]", "{": "}", "<": ">", "\"": "\"", "'": "'",
                                  "`": "`", "*": "*", "_": "_", "~": "~", "=": "=" })

  function typePair(typed) {
    var close = pairs[typed]
    if (selectionStart !== selectionEnd) {
      if (!close) return false
      replace(selectionStart, selectionEnd, typed + selectedText.replace(/\u2029/g, "\n") + close, anchor() + 1, cursorPosition + 1)
      return true
    }
    var before = text.slice(cursorPosition - 1, cursorPosition)
    var after = text.slice(cursorPosition, cursorPosition + 1)
    if (")]}\"`".indexOf(typed) >= 0 && after === typed && !needsClosing(typed)) {
      cursorPosition++
      return true
    }
    // Nothing closes itself right before a word.
    if ("([{\"`".indexOf(typed) < 0 || !/^[\s)\]}]?$/.test(after)) return false
    // A quote after a word or another quote ends something, or is a ``` fence.
    if (typed === close && (before === typed || /\w/.test(before))) return false
    insert(cursorPosition, typed + close)
    cursorPosition--
    return true
  }

  // Whether the line has an open bracket still waiting for this one.
  function needsClosing(bracket) {
    var open = { ")": "(", "]": "[", "}": "{" }[bracket]
    if (!open) return false
    var line = text.slice(lineStart(cursorPosition), lineEnd(cursorPosition))
    return line.split(open).length > line.split(bracket).length
  }

  // Enter after a ``` that starts a code block adds the one that ends it.
  function closeFence() {
    if (selectionStart !== selectionEnd || cursorPosition !== lineEnd(cursorPosition)) return false
    var fence = Markdown.missingFence(lines, firstSourceLine)
    if (!fence) return false
    var inside = cursorPosition + 1
    insert(cursorPosition, "\n\n" + /^ */.exec(lines[firstSourceLine])[0] + fence)
    cursorPosition = inside
    return true
  }

  // The current line's list or quote mark, unless it's in a code block or the
  // cursor is before the end of the mark.
  function currentMark() {
    if (selectionStart !== selectionEnd || previews[firstSourceLine].code) return null
    var mark = Markdown.lineMark(lines[firstSourceLine])
    return mark && cursorPosition - lineStart(cursorPosition) >= mark.length ? mark : null
  }

  // Enter in a list or a quote goes on with it, and on an empty item leaves it.
  function continueList() {
    var mark = currentMark()
    if (!mark) return false
    var line = firstSourceLine, source = lines[line]
    if (!source.slice(mark.length).trim()) return leaveList()
    var column = cursorPosition - lineStart(cursorPosition)
    var changed = lines.slice()
    changed.splice(line, 1, source.slice(0, column), mark.next + source.slice(column))
    if (!Markdown.renumber(changed, line + 1, line + 1)) return false
    var cursor = positionIn(changed, line + 1, Markdown.lineMark(changed[line + 1]).length)
    setLines(changed, cursor, cursor)
    return true
  }

  // Typing "a. " in an empty item changes the kind of its list.
  function retypeMark() {
    var line = firstSourceLine
    if (!currentMark() || cursorPosition !== lineEnd(cursorPosition)) return false
    var changed = Markdown.retypeList(lines, line)
    if (!changed) return false
    var cursor = positionIn(changed, line, changed[line].length)
    setLines(changed, cursor, cursor)
    return true
  }

  // Backspace right after the mark, or Enter on an empty item, moves a nested
  // item out a level and takes the mark off any other.
  function leaveList() {
    var mark = currentMark()
    if (!mark || cursorPosition - lineStart(cursorPosition) !== mark.length) return false
    var line = firstSourceLine
    var changed = lines.slice()
    changed[line] = mark.ended + lines[line].slice(mark.length)
    if (Markdown.listItem(changed[line])) Markdown.renumber(changed, line, line)
    var cursor = positionIn(changed, line, changed[line].length - (lines[line].length - mark.length))
    setLines(changed, cursor, cursor)
    return true
  }

  function followLink() {
    var line = lines[lineCountOf(text.slice(0, cursorPosition)) - 1]
    var column = cursorPosition - lineStart(cursorPosition)
    // The cursor right after a link counts as on it.
    var url = Markdown.linkAt(line, column) || Markdown.linkAt(line, column - 1)
    if (url) linkFollowed(url)
  }

  // Backspace between the two marks of an empty pair takes both.
  function removePair() {
    var before = text.slice(cursorPosition - 1, cursorPosition)
    if (selectionStart !== selectionEnd || !before || "([{\"`".indexOf(before) < 0) return false
    if (text[cursorPosition] !== pairs[before]) return false
    remove(cursorPosition - 1, cursorPosition + 1)
    return true
  }

  // Runs the command for a key press; false when it isn't one of these.
  function handleKey(event) {
    var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)
    var key = event.key
    var enter = key === Qt.Key_Return || key === Qt.Key_Enter
    var up = key === Qt.Key_Up, down = key === Qt.Key_Down

    if ((mods === 0 || mods === Qt.ShiftModifier) && event.text.length === 1 && typePair(event.text)) return true
    if (mods === 0 && key === Qt.Key_Space && retypeMark()) return true
    if (mods === 0 && key === Qt.Key_Backspace && (removePair() || leaveList() || removeBreak(-1))) return true
    if (mods === 0 && key === Qt.Key_Delete && removeBreak(1)) return true
    if (mods === 0 && enter && (closeFence() || continueList())) return true

    if (mods === Qt.AltModifier && (up || down)) moveLines(up ? -1 : 1)
    else if (mods === (Qt.AltModifier | Qt.ShiftModifier) && (up || down)) copyLines(up ? -1 : 1)
    else if (mods === Qt.ControlModifier && enter) insertLine(1)
    else if (mods === Qt.ShiftModifier && enter) insert(cursorPosition, "\n")
    else if (mods === Qt.AltModifier && enter) followLink()
    else if (mods === Qt.ControlModifier && key === Qt.Key_L) selectLines()
    else if (mods === Qt.ControlModifier && key === Qt.Key_BracketRight) indentLines(1)
    else if (mods === Qt.ControlModifier && key === Qt.Key_BracketLeft) indentLines(-1)
    else if (mods === 0 && key === Qt.Key_Tab) {
      if (selectedText.length || (currentMark() && !Markdown.quoteMarks(lines[firstSourceLine]))) indentLines(1)
      else insert(cursorPosition, indent)
    }
    else if (mods === Qt.ControlModifier && key === Qt.Key_Z) undoEdit()
    else if (mods === Qt.ControlModifier && key === Qt.Key_Y) redoEdit()
    else if (key === Qt.Key_Backtab) indentLines(-1)
    else if (mods === Qt.ControlModifier && (key === Qt.Key_C || key === Qt.Key_X)) copyOrCut(key === Qt.Key_X)
    else if (mods === (Qt.ControlModifier | Qt.ShiftModifier)) {
      if (enter) insertLine(-1)
      else if (key === Qt.Key_K) deleteLines()
      else if (key === Qt.Key_Z) redoEdit()
      // What Super+C and Super+V send while a terminal is the active window,
      // which it stays behind the panel.
      else if (key === Qt.Key_C) copyOrCut(false)
      else if (key === Qt.Key_V) paste()
      else return false
    }
    else return false
    return true
  }
}
