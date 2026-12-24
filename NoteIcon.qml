import QtQuick
import QtQuick.Shapes

// A sticky note with a peeled corner and two eyes.
Item {
  id: root

  property color color

  Shape {
    // Drawn on a 14 by 14 grid, the usual size of a bar icon, so its edges land
    // on whole pixels there.
    width: 14
    height: 14
    scale: root.width / 14
    transformOrigin: Item.TopLeft
    preferredRendererType: Shape.CurveRenderer

    ShapePath {
      fillColor: root.color
      fillRule: ShapePath.OddEvenFill
      strokeWidth: -1
      PathSvg {
        path: "M3 1 H11 Q13 1 13 3 V8 H10 Q8 8 8 10 V13 H3 Q1 13 1 11 V3 Q1 1 3 1 Z"
          + "M13 9 L9 13 V10 Q9 9 10 9 Z"
          + "M4 4 H6 V7 H4 Z M8 4 H10 V7 H8 Z"
      }
    }
  }
}
