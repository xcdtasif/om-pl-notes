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

  onActiveChanged: active ? begin() : save()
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
      anchors { left: parent.left; right: parent.right; top: parent.top }
      iconText: "󰐕"
      text: root.strings.t("new")
      tooltipText: "Ctrl+N"
      leftAlign: true
      onClicked: root.newNote()
    }

    ListView {
      id: list
      anchors { left: parent.left; right: parent.right; top: newButton.bottom; bottom: parent.bottom; topMargin: Style.space(6) }
      clip: true
      spacing: Style.space(2)
      boundsBehavior: Flickable.StopAtBounds
      model: root.notes
      currentIndex: root.notes.indexOf(root.currentNote)

      WheelScroll { flickable: list }

      delegate: CursorSurface {
        id: row
        required property var modelData
        width: list.width
        height: label.implicitHeight + Style.space(12)
        current: modelData.name === root.current
        hasCursor: mouse.containsMouse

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
          onClicked: root.openNote(row.modelData.name)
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
    // Shown for as long as the note doesn't fit: by itself it would only show
    // while the Flickable moves, which WheelScroll doesn't count as.
    ScrollBar.vertical: ScrollBar {
      id: scrollBar
      readonly property bool inUse: pressed || scrollHover.hovered
      policy: scroll.contentHeight > scroll.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
      minimumSize: 0.1
      padding: 0
      width: root.gap
      HoverHandler { id: scrollHover; cursorShape: Qt.ArrowCursor }
      contentItem: Item {
        Rectangle {
          anchors.horizontalCenter: parent.horizontalCenter
          width: Style.space(scrollBar.inUse ? 4 : 3)
          height: parent.height
          radius: width / 2
          color: Commons.Color.popups.text
          opacity: scrollBar.inUse ? 0.4 : 0.2
        }
      }
    }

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

      Keys.onPressed: function(event) {
        var mods = event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.ShiftModifier | Qt.MetaModifier)
        event.accepted = true
        if (event.key === Qt.Key_Escape && noteText.selectedText) noteText.deselect()
        else if (event.key === Qt.Key_Escape) root.closeRequested()
        else if (mods === Qt.ControlModifier && event.key === Qt.Key_N) root.newNote()
        else if (mods === Qt.ControlModifier && event.key === Qt.Key_D) root.trash()
        else if (mods === (Qt.ControlModifier | Qt.AltModifier) && event.key === Qt.Key_Up) root.step(-1)
        else if (mods === (Qt.ControlModifier | Qt.AltModifier) && event.key === Qt.Key_Down) root.step(1)
        else event.accepted = noteText.handleKey(event)
      }
    }
  }

  Item {
    id: footer
    anchors { left: scroll.left; right: parent.right; bottom: parent.bottom }
    height: trashButton.height

    Text {
      anchors { left: parent.left; right: trashButton.left; verticalCenter: parent.verticalCenter }
      textFormat: Text.PlainText
      text: root.error ? root.strings.t(root.error)
        : root.currentNote ? new Date(root.currentNote.time).toLocaleString(Qt.locale(Commons.I18n.formatLocale), "hh-mm :: dd-MM-yy") : ""
      elide: Text.ElideRight
      color: root.error ? Commons.Color.urgent : Commons.Color.popups.text
      opacity: root.error ? 1 : 0.6
      font.family: Style.font.family
      font.pixelSize: Style.font.caption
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
