pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// The panel's shortcuts, shown over the note.
Rectangle {
  id: root

  required property var strings
  required property real listWidth
  readonly property alias flickable: scroll

  // Each action is a key into strings.
  readonly property var groups: [
    { title: "keys.notes", rows: [
      ["Ctrl+N", "keys.new"],
      ["Ctrl+Alt+Up / Down", "keys.step"],
      ["Ctrl+D", "keys.trash"],
      ["Esc", "keys.close"],
      ["Ctrl+/", "keys.list"]
    ] },
    { title: "keys.search", rows: [
      ["Ctrl+P", "keys.titles"],
      ["Ctrl+F", "keys.find"],
      ["Enter", "keys.next"],
      ["Shift+Enter", "keys.previous"]
    ] },
    { title: "keys.lines", rows: [
      ["Alt+Up / Down", "keys.move"],
      ["Shift+Alt+Up / Down", "keys.copy"],
      ["Ctrl+Shift+K", "keys.delete"],
      ["Ctrl+Enter", "keys.below"],
      ["Ctrl+Shift+Enter", "keys.above"],
      ["Shift+Enter", "keys.plain"],
      ["Ctrl+L", "keys.select"],
      ["Ctrl+] / [", "keys.indent"],
      ["Tab", "keys.tab"],
      ["Ctrl+C / X", "keys.cut"]
    ] },
    { title: "keys.links", rows: [
      ["Alt+Enter", "keys.follow"],
      ["Ctrl+Click", "keys.click"]
    ] }
  ]

  function scrollBy(distance) {
    scroll.contentY = Math.max(0, Math.min(scroll.contentY + distance, scroll.contentHeight - scroll.height))
  }

  color: Qt.alpha(Commons.Color.popups.background, 1)

  // Keep clicks from reaching the note underneath.
  MouseArea { anchors.fill: parent; hoverEnabled: true }

  Flickable {
    id: scroll
    anchors.fill: parent
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    contentHeight: column.height
    ScrollBar.vertical: SlimScrollBar { flickable: scroll }

    WheelScroll { flickable: scroll }

    Column {
      id: column
      width: root.listWidth
      topPadding: Style.space(4)
      spacing: Style.space(16)

      Repeater {
        model: root.groups

        Column {
          id: group
          required property var modelData
          width: column.width
          spacing: Style.space(6)

          Label {
            text: root.strings.t(group.modelData.title)
            color: Commons.Color.accent
            font.bold: true
          }

          Repeater {
            model: group.modelData.rows

            Item {
              id: row
              required property var modelData
              width: group.width
              height: action.height

              Label {
                id: action
                anchors { left: parent.left; right: keys.left; rightMargin: Style.space(12) }
                text: root.strings.t(row.modelData[1])
                wrapMode: Text.Wrap
              }

              Label {
                id: keys
                anchors.right: parent.right
                text: row.modelData[0]
                opacity: 0.6
              }
            }
          }
        }
      }
    }
  }

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }
}
