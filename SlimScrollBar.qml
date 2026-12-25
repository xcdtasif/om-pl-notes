import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons

// The scroll bar of a Flickable that reaches over the panel's padding. Shown
// for as long as the content doesn't fit: by itself it would only show while
// the Flickable moves, which WheelScroll doesn't count as.
ScrollBar {
  id: root

  required property Flickable flickable
  readonly property bool inUse: pressed || hover.hovered

  policy: flickable.contentHeight > flickable.height ? ScrollBar.AlwaysOn : ScrollBar.AlwaysOff
  minimumSize: 0.1
  padding: 0
  width: Style.spacing.popupPadding
  HoverHandler { id: hover; cursorShape: Qt.ArrowCursor }
  contentItem: Item {
    Rectangle {
      anchors.horizontalCenter: parent.horizontalCenter
      width: Style.space(root.inUse ? 4 : 3)
      height: parent.height
      radius: width / 2
      color: Commons.Color.popups.text
      opacity: root.inUse ? 0.4 : 0.2
    }
  }
}
