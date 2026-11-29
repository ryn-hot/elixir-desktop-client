import QtQuick
import QtQuick.Shapes

// Simple line icons on a 24x24 grid. Icon { name: "home"; size: 20; color: "white" }
Item {
    id: root
    property string name: "home"
    property real size: 20
    property color color: "white"
    property real strokeWidth: 1.8
    property bool filled: name === "play" || name === "star-fill" || name === "dot"
    implicitWidth: size; implicitHeight: size
    width: size; height: size
    readonly property var paths: ({
        "home": "M3 11 L12 3 L21 11 M5 9.5 V20 H10 V14 H14 V20 H19 V9.5",
        "search": "M4 11 a7 7 0 1 0 14 0 a7 7 0 1 0 -14 0 M16.2 16.2 L21 21",
        "play": "M7.5 4.8 L19 12 L7.5 19.2 Z",
        "pause": "M8.5 5 V19 M15.5 5 V19",
        "download": "M12 3.5 V15 M7 10.5 L12 15.5 L17 10.5 M4.5 20 H19.5",
        "sliders": "M4 7 H12.5 M16.5 7 H20 M4 17 H7.5 M11.5 17 H20 M12.5 7 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0 M7.5 17 a2 2 0 1 0 4 0 a2 2 0 1 0 -4 0",
        "tv": "M3 5.5 H21 V16.5 H3 Z M8 20.5 H16 M12 16.5 V20.5",
        "film": "M4 4 H20 V20 H4 Z M8 4 V20 M16 4 V20 M4 9.3 H8 M4 14.7 H8 M16 9.3 H20 M16 14.7 H20",
        "check": "M5 12.5 L10 17.5 L19 7",
        "check-circle": "M3 12 a9 9 0 1 0 18 0 a9 9 0 1 0 -18 0 M8 12.3 L11 15.3 L16.2 9.3",
        "chevron-right": "M9 5 L16 12 L9 19",
        "chevron-left": "M15 5 L8 12 L15 19",
        "chevron-down": "M5 9 L12 16 L19 9",
        "chevron-up": "M5 15 L12 8 L19 15",
        "plus": "M12 5 V19 M5 12 H19",
        "minus": "M5 12 H19",
        "shield": "M12 3 L20 6 V11.5 C20 16 16.5 19.5 12 21 C7.5 19.5 4 16 4 11.5 V6 Z",
        "shield-check": "M12 3 L20 6 V11.5 C20 16 16.5 19.5 12 21 C7.5 19.5 4 16 4 11.5 V6 Z M8.5 12 L11 14.5 L15.5 9.5",
        "clock": "M3 12 a9 9 0 1 0 18 0 a9 9 0 1 0 -18 0 M12 7 V12 L15.5 14",
        "star": "M12 3.5 L14.6 9 L20.5 9.8 L16.2 13.9 L17.3 19.8 L12 17 L6.7 19.8 L7.8 13.9 L3.5 9.8 L9.4 9 Z",
        "star-fill": "M12 3.5 L14.6 9 L20.5 9.8 L16.2 13.9 L17.3 19.8 L12 17 L6.7 19.8 L7.8 13.9 L3.5 9.8 L9.4 9 Z",
        "user": "M8 8 a4 4 0 1 0 8 0 a4 4 0 1 0 -8 0 M4 20.5 C4 16.5 7.5 14.5 12 14.5 C16.5 14.5 20 16.5 20 20.5",
        "more": "M5 12 a1 1 0 1 0 2 0 a1 1 0 1 0 -2 0 M11 12 a1 1 0 1 0 2 0 a1 1 0 1 0 -2 0 M17 12 a1 1 0 1 0 2 0 a1 1 0 1 0 -2 0",
        "close": "M6 6 L18 18 M18 6 L6 18",
        "warning": "M12 4 L21.5 20 H2.5 Z M12 10 V14.5 M12 17.3 V17.4",
        "grid": "M4 4 H10 V10 H4 Z M14 4 H20 V10 H14 Z M4 14 H10 V20 H4 Z M17 14 V20 M14 17 H20",
        "live": "M10.5 12 a1.5 1.5 0 1 0 3 0 a1.5 1.5 0 1 0 -3 0 M7.5 7.5 a6.4 6.4 0 0 0 0 9 M16.5 7.5 a6.4 6.4 0 0 1 0 9 M4.6 4.6 a10.5 10.5 0 0 0 0 14.8 M19.4 4.6 a10.5 10.5 0 0 1 0 14.8",
        "folder": "M3 6.5 H9.5 L11.5 8.5 H21 V19 H3 Z",
        "globe": "M3 12 a9 9 0 1 0 18 0 a9 9 0 1 0 -18 0 M3 12 H21 M12 3 C8.5 6.5 8.5 17.5 12 21 M12 3 C15.5 6.5 15.5 17.5 12 21",
        "bell": "M6 16.5 V11 a6 6 0 0 1 12 0 V16.5 L20 18.5 H4 Z M10 21 H14",
        "eye": "M2.5 12 C5.5 6.5 18.5 6.5 21.5 12 C18.5 17.5 5.5 17.5 2.5 12 Z M9.5 12 a2.5 2.5 0 1 0 5 0 a2.5 2.5 0 1 0 -5 0",
        "heart": "M12 20 C4 14.5 3 10.5 5 7.5 C7 4.8 10.5 5.3 12 8 C13.5 5.3 17 4.8 19 7.5 C21 10.5 20 14.5 12 20 Z",
        "refresh": "M20 12 a8 8 0 1 1 -2.6 -5.9 M20 4 V8.5 H15.5",
        "trash": "M4 7 H20 M9 7 V4.5 H15 V7 M6.5 7 L7.5 20 H16.5 L17.5 7 M10 11 V16.5 M14 11 V16.5",
        "lock": "M6 11 H18 V20 H6 Z M8.5 11 V8 a3.5 3.5 0 0 1 7 0 V11",
        "subtitles": "M3 6 H21 V18 H3 Z M7 11 H11 M13 11 H17 M7 14.5 H9 M11 14.5 H17",
        "volume": "M4 9.5 H7.5 L12 5.5 V18.5 L7.5 14.5 H4 Z M15.5 9 a4.5 4.5 0 0 1 0 6 M18 6.5 a8.5 8.5 0 0 1 0 11",
        "fullscreen": "M4 9 V4 H9 M15 4 H20 V9 M20 15 V20 H15 M9 20 H4 V15",
        "info": "M3 12 a9 9 0 1 0 18 0 a9 9 0 1 0 -18 0 M12 11 V16.5 M12 7.6 V7.7",
        "list": "M4 6 H20 M4 12 H20 M4 18 H20",
        "arrow-right": "M4 12 H20 M14 6 L20 12 L14 18",
        "dot": "M8 12 a4 4 0 1 0 8 0 a4 4 0 1 0 -8 0",
        // added for the app: the design's sidebar had no Anime entry, the app has one
        "sparkle": "M12 3 L13.9 10.1 L21 12 L13.9 13.9 L12 21 L10.1 13.9 L3 12 L10.1 10.1 Z",
        "shield-off": "M12 3 L20 6 V11.5 C20 16 16.5 19.5 12 21 C7.5 19.5 4 16 4 11.5 V6 Z M9 9.5 L15 15.5 M15 9.5 L9 15.5",
        "sign-out": "M10 4 H5 V20 H10 M15 8 L19 12 L15 16 M9 12 H19",
        "volume-off": "M4 9.5 H7.5 L12 5.5 V18.5 L7.5 14.5 H4 Z M15.5 9.5 L20.5 14.5 M20.5 9.5 L15.5 14.5",
        "volume-low": "M4 9.5 H7.5 L12 5.5 V18.5 L7.5 14.5 H4 Z M15.5 9 a4.5 4.5 0 0 1 0 6",
        "fullscreen-exit": "M9 4 V9 H4 M20 9 H15 V4 M15 20 V15 H20 M4 15 H9 V20",
        "copy": "M9 9 H20 V20 H9 Z M5 15 H4 V4 H15 V5",
        // added for the sign-in card: a password shown as words, the eye crossed through
        "eye-off": "M2.5 12 C5.5 6.5 18.5 6.5 21.5 12 C18.5 17.5 5.5 17.5 2.5 12 Z M9.5 12 a2.5 2.5 0 1 0 5 0 a2.5 2.5 0 1 0 -5 0 M4.5 4.5 L19.5 19.5"
    })
    Shape {
        width: 24; height: 24
        scale: root.size / 24
        transformOrigin: Item.TopLeft
        Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer   // smooth curves, from Qt 6.6
        ShapePath {
            strokeColor: root.filled ? "transparent" : root.color
            strokeWidth: root.filled ? 0 : root.strokeWidth
            fillColor: root.filled ? root.color : "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: root.paths[root.name] || root.paths["dot"] }
        }
    }
}
