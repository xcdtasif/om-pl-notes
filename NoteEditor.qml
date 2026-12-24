pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons

// The text area, with line numbers and VS Code's line-editing keys.
TextArea {
  id: root

  textFormat: TextEdit.PlainText
  wrapMode: TextEdit.Wrap
  selectByMouse: true
  background: null
  padding: Style.space(4)
  leftPadding: gutter + Style.space(12)
  placeholderTextColor: Qt.alpha(Commons.Color.popups.text, 0.5)
  color: Commons.Color.popups.text
  selectionColor: Style.selectionFillFor(Commons.Color.popups.text, Commons.Color.accent)
  selectedTextColor: Commons.Color.popups.text
  font.family: Style.font.family
  font.pixelSize: Style.font.body
  tabStopDistance: metrics.advanceWidth("0") * 2

  readonly property string indent: "  "

  FontMetrics { id: metrics; font: root.font }

  // Where each line starts, top to bottom. A wrapped line has one number, so
  // this follows the layout, not only the text.
  readonly property real gutter: metrics.advanceWidth("0") * Math.max(2, String(lineCountOf(text)).length)
  readonly property var lineTops: {
    var layout = [width, contentHeight, leftPadding, font.pixelSize]
    var tops = []
    for (let at = 0; ; at++) {
      tops.push(positionToRectangle(at).y)
      at = text.indexOf("\n", at)
      if (at < 0) return tops
    }
  }

  function lineCountOf(text) { return text.split("\n").length }

  Repeater {
    model: root.lineTops.length
    Text {
      required property int index
      width: root.gutter
      y: root.lineTops[index] || 0
      horizontalAlignment: Text.AlignRight
      textFormat: Text.PlainText
      text: index + 1
      color: root.color
      opacity: 0.4
      font: root.font
    }
  }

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
  // group them, so remember the text between the two and let undo and redo
  // pass over it.
  property var halfway: []

  function replace(start, end, replacement, newAnchor, newCursor) {
    insert(start, replacement)
    halfway = halfway.slice(-99).concat(text)
    remove(start + replacement.length, end + replacement.length)
    select(newAnchor, newCursor)
  }

  function undoEdit() {
    undo()
    if (halfway.indexOf(text) >= 0) undo()
  }

  function redoEdit() {
    redo()
    if (halfway.indexOf(text) >= 0) redo()
  }

  function moveLines(direction) {
    var lines = selectedLines()
    var block = text.slice(lines.start, lines.end)
    var from = anchor(), to = cursorPosition
    if (direction < 0) {
      if (lines.start === 0) return
      const above = lineStart(lines.start - 1)
      const up = lines.start - above
      replace(above, lines.end, block + "\n" + text.slice(above, lines.start - 1), from - up, to - up)
    } else {
      if (lines.end === length) return
      const below = lineEnd(lines.end + 1)
      const down = below - lines.end
      replace(lines.start, below, text.slice(lines.end + 1, below) + "\n" + block,
              Math.min(from + down, length), Math.min(to + down, length))
    }
  }

  function copyLines(direction) {
    var lines = selectedLines()
    var block = text.slice(lines.start, lines.end)
    var shift = direction > 0 ? block.length + 1 : 0
    var from = anchor() + shift, to = cursorPosition + shift
    insert(lines.end, "\n" + block)
    select(from, to)
  }

  function deleteLines() {
    var lines = selectedLines()
    if (lines.end < length) remove(lines.start, lines.end + 1)
    else remove(Math.max(0, lines.start - 1), lines.end)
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

  function indentLines(direction) {
    var lines = selectedLines()
    var block = text.slice(lines.start, lines.end)
    var changed = direction > 0 ? block.replace(/^(?=.)/gm, indent) : block.replace(/^(\t| {1,2})/gm, "")
    if (changed === block) return
    if (selectionStart === selectionEnd) {
      const cursor = Math.max(lines.start, cursorPosition + changed.length - block.length)
      replace(lines.start, lines.end, changed, cursor, cursor)
    } else {
      replace(lines.start, lines.end, changed, lines.start, lines.start + changed.length)
    }
  }

  // With nothing selected, copy and cut take the whole line.
  function copyOrCut(cutting) {
    var selected = selectionStart !== selectionEnd
    var cursor = cursorPosition
    if (!selected) selectLines()
    if (cutting) {
      cut()
    } else {
      copy()
      if (!selected) select(cursor, cursor)
    }
  }

  // Runs the command for a key press; false when it isn't one of these.
  function handleKey(event) {
    var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)
    var key = event.key
    var enter = key === Qt.Key_Return || key === Qt.Key_Enter
    var up = key === Qt.Key_Up, down = key === Qt.Key_Down

    if (mods === Qt.AltModifier && (up || down)) moveLines(up ? -1 : 1)
    else if (mods === (Qt.AltModifier | Qt.ShiftModifier) && (up || down)) copyLines(up ? -1 : 1)
    else if (mods === Qt.ControlModifier && enter) insertLine(1)
    else if (mods === Qt.ControlModifier && key === Qt.Key_L) selectLines()
    else if (mods === Qt.ControlModifier && key === Qt.Key_BracketRight) indentLines(1)
    else if (mods === Qt.ControlModifier && key === Qt.Key_BracketLeft) indentLines(-1)
    else if (mods === 0 && key === Qt.Key_Tab) {
      if (selectedText.length) indentLines(1)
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
