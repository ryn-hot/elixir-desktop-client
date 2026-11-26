import QtQuick

// A season at a glance: one segment per episode. Green is watched, a blue part-fill is part-way,
// grey is not watched, an outline is not in the library yet. The segments shrink to fit the room
// they are given (`maxWidth`), down to 6 px each. When even that does not fit, or past 60
// episodes, they would be too small to read, so the strip draws nothing and the words beside it
// stand alone.
Item {
    id: root
    property var segments: []              // { state: "watched" | "progress" | "unwatched" | "missing", progress }
    property real maxWidth: Number.POSITIVE_INFINITY
    property real segW: 26                 // the widest a segment gets
    property real segH: 6
    property real spacing: 4
    readonly property int cap: 60
    readonly property real minSegW: 6
    readonly property int count: segments !== null && segments !== undefined ? segments.length : 0
    // Whole pixels, so that every segment is drawn the same.
    readonly property real fitW: count > 0 ? Math.min(segW, Math.floor((maxWidth - (count - 1) * spacing) / count)) : 0
    readonly property bool showing: count > 0 && count <= cap && fitW >= minSegW
    // Worked out here rather than left to a layout pass, so that it is right at once.
    implicitWidth: showing ? count * fitW + (count - 1) * spacing : 0
    implicitHeight: segH
    width: implicitWidth; height: implicitHeight
    visible: showing
    // The words beside the strip say the same thing to a screen reader.
    Accessible.ignored: true
    Row {
        spacing: root.spacing
        Repeater {
            model: root.showing ? root.segments : []
            Rectangle {
                required property var modelData
                readonly property string kind: String(modelData.state || "")
                readonly property real progress: Number(modelData.progress || 0)
                objectName: "stripSegment"
                width: root.fitW; height: root.segH; radius: root.segH / 2
                color: kind === "missing" ? "transparent" : kind === "watched" ? Tokens.green : Qt.rgba(1, 1, 1, 0.20)
                border.width: kind === "missing" ? 1 : 0; border.color: Qt.rgba(1, 1, 1, 0.26)
                Rectangle {
                    objectName: "stripSegmentFill"
                    visible: parent.kind === "progress" && parent.progress > 0
                    width: Math.max(parent.height, parent.width * Math.min(1, parent.progress)); height: parent.height; radius: parent.radius
                    color: Tokens.accent
                }
            }
        }
    }
}
