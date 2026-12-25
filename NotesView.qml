pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The list of notes and the editor. Each note is a Markdown file in `folder`;
// its first line is its title. Reads and writes are synchronous, so switching
// notes or closing the panel can't leave a write behind.
Item {
  id: root

  required property var strings
  property bool active: false
  readonly property alias editor: noteText

  signal closeRequested()

  // The space beside the divider, the same as the panel leaves around it all.
  readonly property int gap: Style.spacing.popupPadding

  readonly property string folder: Quickshell.env("HOME") + "/Documents/notes"

  property var notes: []        // { name, time, title }, newest first
  property string current: ""   // file name, or "" for a note not saved yet
  property bool composing: false // a blank note was asked for, so keep it
  property bool dirty: false
  property bool loading: false
  property string error: ""     // key into strings
  readonly property var currentNote: notes.find(function(note) { return note.name === root.current }) || null

  // Searching the titles: the list shows the notes with every word typed.
  property bool searching: false
  property int picked: 0        // the row Enter opens
  readonly property var listed: {
    if (!searching) return notes
    const words = searchField.text.toLowerCase().split(/\s+/).filter(Boolean)
    return notes.filter(function(note) {
      const title = note.title.toLowerCase()
      return words.every(function(word) { return title.indexOf(word) >= 0 })
    })
  }

  // Finding text in the open note: the match being looked at is selected.
  property bool finding: false
  property int findFrom: 0      // where the cursor was, to look from while typing
  readonly property var matches: finding ? noteText.matchesOf(findField.text) : []
  readonly property int matchIndex: {
    const start = noteText.selectionStart, end = noteText.selectionEnd
    return matches.findIndex(function(match) { return match.start === start && match.end === end })
  }

  // The list of shortcuts, over the note.
  property bool helping: false

  onActiveChanged: {
    if (active) {
      begin()
      return
    }
    searching = false
    finding = false
    helping = false
    save()
  }
  Component.onCompleted: if (active) begin()
  Component.onDestruction: save()

  function begin() {
    sync()
    refresh()
  }

  function refresh() {
    if (lister.running) lister.again = true
    else lister.running = true
  }

  function showText(text) {
    loading = true
    noteText.text = text
    noteText.halfway = []
    loading = false
  }

  function show(name) {
    current = name
    composing = false
    file.path = name ? folder + "/" + name : ""
    var text = name ? file.text() : ""
    // Never leave an unreadable file open: typing would overwrite it.
    if (name && !file.readable) {
      current = ""
      file.path = ""
      text = ""
      composing = true
      error = "error.read"
    }
    showText(text)
    noteText.cursorPosition = noteText.length
    noteText.forceActiveFocus()
  }

  function openNote(name) {
    if (name === current || !save()) return
    error = ""
    show(name)
  }

  function newNote() {
    if (!save()) return
    error = ""
    show("")
    composing = true
  }

  function step(direction) {
    var index = notes.indexOf(currentNote) + direction
    if (index >= 0 && index < notes.length) openNote(notes[index].name)
  }

  function search() {
    searchField.clear()
    picked = Math.max(0, notes.indexOf(currentNote))
    searching = true
    helping = false
    searchField.forceActiveFocus()
  }

  function pick(note) {
    if (!note) return
    if (note.name === current) noteText.forceActiveFocus()
    else openNote(note.name)
  }

  function find() {
    if (!findField.activeFocus) {
      const selected = noteText.selectedText
      if (selected && selected.indexOf("\u2029") < 0) findField.text = selected
      findFrom = noteText.selectionStart
    }
    finding = true
    helping = false
    findField.forceActiveFocus()
    findField.selectAll()
  }

  function findTyped() {
    // Called before `matches` follows the text.
    const found = noteText.matchesOf(findField.text)
    if (found.length) noteText.showMatch(found.find(function(match) { return match.start >= findFrom }) || found[0])
    else noteText.select(findFrom, findFrom)
  }

  // The next match in a direction, going around at the ends of the note.
  function findNext(direction) {
    const count = matches.length, at = noteText.cursorPosition
    if (!count) return
    var index = matchIndex + direction
    if (matchIndex < 0) {
      const after = matches.findIndex(function(match) { return match.start >= at })
      index = direction > 0 ? after : (after < 0 ? count : after) - 1
      if (index < 0 && direction > 0) index = 0
    }
    noteText.showMatch(matches[(index + count) % count])
  }

  function toggleHelp() {
    if (helping) {
      noteText.forceActiveFocus()
      return
    }
    searching = false
    helping = true
    shortcuts.item.forceActiveFocus()
  }

  // The keys that work wherever the keyboard is in the panel.
  function handleKey(event) {
    var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)
    if (mods === Qt.ControlModifier && event.key === Qt.Key_N) newNote()
    else if (mods === Qt.ControlModifier && event.key === Qt.Key_P) search()
    else if (mods === Qt.ControlModifier && event.key === Qt.Key_F) find()
    // Some keyboards have the slash on Shift.
    else if ((mods & ~Qt.ShiftModifier) === Qt.ControlModifier && event.key === Qt.Key_Slash) toggleHelp()
    else if (mods === (Qt.ControlModifier | Qt.AltModifier) && event.key === Qt.Key_Up) step(-1)
    else if (mods === (Qt.ControlModifier | Qt.AltModifier) && event.key === Qt.Key_Down) step(1)
    else return false
    return true
  }

  // Take in a change made to the open note by another program or by the
  // panel on another monitor, unless there is typing here still to save.
  // Returns whether there was one.
  function sync() {
    if (!current || dirty) return false
    file.reload()
    var text = file.text()
    if (!file.readable) {
      show("")
    } else if (text !== noteText.text) {
      const position = noteText.cursorPosition
      showText(text)
      noteText.cursorPosition = Math.min(position, noteText.length)
    } else {
      return false
    }
    return true
  }

  // False when the text could not be written; it then stays in the editor.
  function save() {
    saveTimer.stop()
    if (!dirty) return true
    if (!current) {
      if (!noteText.text.trim()) {
        dirty = false
        return true
      }
      current = Qt.formatDateTime(new Date(), "yyyy-MM-dd HHmmss-zzz") + ".md"
      file.path = folder + "/" + current
      composing = false
    }
    // FileView ignores text it already tried to write, even if that failed,
    // so make it read the disk again before a retry.
    if (file.failed) {
      file.reload()
      file.text()
    }
    file.failed = false
    file.setText(noteText.text)
    if (file.failed) {
      error = "error.save"
      return false
    }
    dirty = false
    error = ""
    refresh()
    return true
  }

  function trash() {
    if (trasher.running || !save()) return
    if (!current) {
      showText("")
      return
    }
    trasher.command = ["gio", "trash", "--", folder + "/" + current]
    show("")
    trasher.running = true
  }

  function findStatus() {
    if (!findField.text) return ""
    if (!matches.length) return strings.t("find.none")
    // With the cursor elsewhere, none of them is the one being looked at.
    return strings.t("find.count").arg(matchIndex < 0 ? "?" : Commons.I18n.formatNumber(matchIndex + 1))
      .arg(Commons.I18n.formatNumber(matches.length))
  }

  FileView {
    id: file
    property bool failed: false
    // FileView's own `loaded` stays true after a permission error.
    property bool readable: false
    onLoaded: readable = true
    onLoadFailed: readable = false
    preload: false
    blockAllReads: true
    blockWrites: true
    watchChanges: true
    printErrors: false
    onSaveFailed: failed = true
    // Also called for the panel's own writes, which save() lists already.
    onFileChanged: if (root.sync()) root.refresh()
  }

  // Counts from the first unsaved change, so nonstop typing is saved too.
  Timer {
    id: saveTimer
    interval: 800
    onTriggered: root.save()
  }

  Process {
    id: lister
    property bool again: false
    command: ["bash", Qt.resolvedUrl("list-notes.sh").toString().replace("file://", ""), root.folder]
    stdout: StdioCollector { id: listing }
    onExited: function(code) {
      // The folder changed while it was being read; read it again.
      if (again) {
        again = false
        Qt.callLater(root.refresh)
        return
      }
      if (code !== 0) {
        root.error = "error.list"
        return
      }
      root.notes = listing.text.split("\n").filter(Boolean).map(function(line) {
        var fields = line.split("\t")
        return { time: Number(fields[0]) * 1000, name: fields[1], title: fields[2].replace(/^\s*#+\s+/, "").trim() }
      })
      if (!root.dirty && !root.composing && !root.currentNote) {
        root.show(root.notes.length ? root.notes[0].name : "")
      }
    }
  }

  Process {
    id: trasher
    onExited: function(code) {
      if (code !== 0) root.error = "error.trash"
      root.refresh()
    }
  }

  Item {
    id: sidebar
    anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
    // About a third, plus what the note would have left over beside its last
    // whole character, so the text ends right at the panel's padding.
    width: {
      const third = Math.round(parent.width * 0.32)
      return third + Math.floor((parent.width - third - root.gap * 2 - divider.width - noteText.numberGap) % noteText.cell)
    }

    Button {
      id: newButton
      visible: !root.searching
      anchors { left: parent.left; right: parent.right; top: parent.top }
      iconText: "󰐕"
      text: root.strings.t("new")
      tooltipText: "Ctrl+N"
      leftAlign: true
      onClicked: root.newNote()
    }

    TextField {
      id: searchField
      visible: root.searching
      anchors.fill: newButton
      foreground: Commons.Color.popups.text
      verticalPadding: 0
      placeholderText: root.strings.t("search")
      onTextChanged: root.picked = 0
      Keys.onPressed: function(event) {
        event.accepted = true
        if (event.key === Qt.Key_Escape) noteText.forceActiveFocus()
        else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.pick(root.listed[root.picked])
        else if (root.handleKey(event)) return
        else if (event.key === Qt.Key_Up) root.picked = Math.max(0, root.picked - 1)
        else if (event.key === Qt.Key_Down) root.picked = Math.max(0, Math.min(root.listed.length - 1, root.picked + 1))
        else event.accepted = false
      }
    }

    Text {
      visible: root.searching && !root.listed.length
      anchors { left: list.left; right: list.right; top: list.top; margins: Style.spacing.controlPaddingX; topMargin: Style.space(6) }
      textFormat: Text.PlainText
      text: root.strings.t("search.none")
      elide: Text.ElideRight
      color: Commons.Color.popups.text
      opacity: 0.6
      font.family: Style.font.family
      font.pixelSize: Style.font.body
    }

    ListView {
      id: list
      anchors { left: parent.left; right: parent.right; top: newButton.bottom; bottom: parent.bottom; topMargin: Style.space(6) }
      clip: true
      spacing: Style.space(2)
      boundsBehavior: Flickable.StopAtBounds
      // Keeps the rows when the notes are listed again, so a hovered one
      // doesn't flash each time a note is saved.
      model: ScriptModel {
        objectProp: "name"
        values: root.listed
      }
      currentIndex: {
        const shown = root.listed
        return root.searching ? Math.min(root.picked, shown.length - 1) : shown.indexOf(root.currentNote)
      }

      WheelScroll { flickable: list }

      delegate: CursorSurface {
        id: row
        required property var modelData
        required property int index
        width: list.width
        height: label.implicitHeight + Style.space(12)
        current: modelData.name === root.current
        hasCursor: root.searching ? index === list.currentIndex : mouse.containsMouse

        Text {
          id: label
          anchors { left: parent.left; right: parent.right; verticalCenter: parent.verticalCenter; margins: Style.spacing.controlPaddingX }
          textFormat: Text.PlainText
          text: row.modelData.title || root.strings.t("empty")
          elide: Text.ElideRight
          color: Commons.Color.popups.text
          opacity: row.modelData.title ? 1 : 0.6
          font.family: Style.font.family
          font.pixelSize: Style.font.body
        }

        MouseArea {
          id: mouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: root.pick(row.modelData)
        }
      }
    }
  }

  Rectangle {
    id: divider
    anchors { left: sidebar.right; top: parent.top; bottom: parent.bottom; leftMargin: root.gap }
    width: 1
    color: Commons.Color.popups.text
    opacity: 0.15
  }

  Flickable {
    id: scroll
    // Reaches over the panel's padding, which leaves room for the scroll bar.
    anchors { left: divider.right; right: parent.right; top: parent.top; bottom: footer.top; leftMargin: root.gap; rightMargin: -root.gap; bottomMargin: Style.space(6) }
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: SlimScrollBar { flickable: scroll }

    WheelScroll { flickable: scroll }

    contentWidth: width
    contentHeight: noteText.seenHeight

    NoteEditor {
      id: noteText
      flickable: scroll
      rightPadding: root.gap
      placeholderText: root.strings.t("placeholder")
      copiedText: root.strings.t("copied")

      // Close the panel, which would otherwise stay in front of the browser.
      onLinkFollowed: function(url) {
        Quickshell.execDetached(["xdg-open", url])
        root.closeRequested()
      }

      onTextChanged: {
        if (root.loading) return
        root.dirty = true
        if (!saveTimer.running) saveTimer.start()
      }

      // Going back to the note, by any way, ends a search for another one and
      // puts the shortcuts away.
      onActiveFocusChanged: {
        if (!activeFocus) return
        root.searching = false
        root.helping = false
      }

      Keys.onPressed: function(event) {
        var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)
        event.accepted = true
        if (event.key === Qt.Key_Escape && noteText.selectedText) noteText.deselect()
        else if (event.key === Qt.Key_Escape && root.finding) root.finding = false
        else if (event.key === Qt.Key_Escape) root.closeRequested()
        else if (root.handleKey(event)) return
        else if (mods === Qt.ControlModifier && event.key === Qt.Key_D) root.trash()
        else event.accepted = noteText.handleKey(event)
      }
    }
  }

  // Only built while it's shown.
  Loader {
    id: shortcuts
    anchors.fill: scroll
    active: root.helping
    sourceComponent: ShortcutList {
      listWidth: noteText.leftPadding + noteText.shadeWidth
      strings: root.strings
      Keys.onPressed: function(event) {
        const step = event.key === Qt.Key_PageUp || event.key === Qt.Key_PageDown ? height : Style.space(40)
        event.accepted = true
        if (event.key === Qt.Key_Escape) root.toggleHelp()
        else if (root.handleKey(event)) return
        else if (event.key === Qt.Key_Up || event.key === Qt.Key_PageUp) scrollBy(-step)
        else if (event.key === Qt.Key_Down || event.key === Qt.Key_PageDown) scrollBy(step)
      }
    }
  }

  Item {
    id: footer
    anchors { left: scroll.left; right: parent.right; bottom: parent.bottom }
    height: trashButton.height

    TextField {
      id: findField
      visible: root.finding
      anchors { left: parent.left; top: parent.top; bottom: parent.bottom }
      width: Math.round(parent.width * 0.55)
      foreground: Commons.Color.popups.text
      verticalPadding: 0
      placeholderText: root.strings.t("find")
      onTextEdited: root.findTyped()
      Keys.onPressed: function(event) {
        event.accepted = true
        if (event.key === Qt.Key_Escape) {
          noteText.forceActiveFocus()
          root.finding = false
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) root.findNext(event.modifiers & Qt.ShiftModifier ? -1 : 1)
        else event.accepted = root.handleKey(event)
      }
    }

    Text {
      anchors { left: root.finding ? findField.right : parent.left; right: helpButton.left; verticalCenter: parent.verticalCenter; leftMargin: root.finding ? Style.space(10) : 0 }
      textFormat: Text.PlainText
      text: root.error ? root.strings.t(root.error)
        : root.finding ? root.findStatus()
        : root.currentNote ? new Date(root.currentNote.time).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "hh-mm :: dd-MM-yy") : ""
      elide: Text.ElideRight
      color: root.error ? Commons.Color.urgent : Commons.Color.popups.text
      opacity: root.error ? 1 : 0.6
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
    }

    PanelActionButton {
      id: helpButton
      anchors { right: trashButton.left; verticalCenter: parent.verticalCenter; rightMargin: Style.space(8) }
      color: "transparent"
      iconText: "󰥻"
      tooltipText: root.strings.t("shortcuts") + " (Ctrl+/)"
      onClicked: root.toggleHelp()
    }

    TextMetrics {
      id: trashIcon
      text: trashButton.iconText
      font.family: trashButton.fontFamily
      font.pixelSize: trashButton.fontSize
    }

    PanelActionButton {
      id: trashButton
      // The icon, not the button around it, ends where the note's text does.
      readonly property real iconRight: Math.round((width - trashIcon.advanceWidth) / 2) + trashIcon.tightBoundingRect.right
      x: Math.round(noteText.leftPadding + noteText.shadeWidth - iconRight)
      color: "transparent"
      anchors.verticalCenter: parent.verticalCenter
      iconText: "󰩺"
      tooltipText: root.strings.t("trash") + " (Ctrl+D)"
      hoverColor: Commons.Color.urgent
      enabled: root.current !== ""
      onClicked: root.trash()
    }
  }
}
