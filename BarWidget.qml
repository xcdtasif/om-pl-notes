pragma ComponentBehavior: Bound

import QtQuick
import qs.Commons
import qs.Ui

// The bar icon, and the panel it opens. The notes themselves live in
// NotesView, which is built the first time the panel opens.
BarWidget {
  id: root
  moduleName: "xcdtasif.notes"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  // open/close/opened are what `omarchy-shell shell toggle` looks for.
  property bool opened: false
  property bool popoutSwitchClosing: false

  function open() { opened = true }
  function close() { opened = false }
  function closeForPopoutSwitch() {
    popoutSwitchClosing = true
    close()
    Qt.callLater(function() { root.popoutSwitchClosing = false })
  }

  Translations { id: catalog; directory: Qt.resolvedUrl("i18n") }

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    // The icon is a drawing, so the label only makes the button count as filled.
    text: " "
    labelVisible: false
    fixedWidth: vertical ? -1 : Style.bar.iconSlot
    fixedHeight: vertical ? Style.bar.iconSlot : -1
    tooltipText: catalog.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) root.opened = !root.opened
    }

    NoteIcon {
      anchors.centerIn: parent
      width: Style.bar.iconSize
      height: width
      scale: button.pressScale
      color: button.foreground
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: loadedContent ? loadedContent.editor : null
    contentWidth: fittedContentWidth(Style.space(620))
    contentHeight: fittedContentHeight(Style.space(400))

    content: NotesView {
      anchors.fill: parent
      strings: catalog
      active: root.opened
      onCloseRequested: root.close()
    }
  }
}
