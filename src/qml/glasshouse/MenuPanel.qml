import QtQuick
import QtQuick.Effects

// The glass menu a Select opens: a short list with a tick on the row that is true now.
// Up and Down move the highlight, Return or Enter picks it.
//
// A row may carry a quiet second line under its label (`notes`, one per row, "" for none), and a
// row may be greyed (`disabledRows`, the rows' places): drawn in the quiet grey, never lit, and
// not picked by the pointer or the keys, which step over it. Used where a choice cannot be made
// now and the menu says why in words. Without either the menu is as it always was.
Item {
    id: root
    property Item source: null           // what to blur behind the menu
    property var options: []             // the labels
    property var notes: []               // a quiet line under each label, "" for none
    property var disabledRows: []        // the places of the rows that cannot be picked
    property int index: -1               // ticked row
    property int hoveredIndex: -1        // highlighted row, by pointer or keys
    // True while a greyed row is held down by the pointer: the menu that holds this panel stays
    // open at its release, since that press chose nothing. Only ever true with `disabledRows`.
    property bool greyedHeld: false
    signal picked(int i)
    function noteOf(i) {
        return notes && i < notes.length && notes[i] !== undefined && notes[i] !== null ? String(notes[i]) : ""
    }
    function rowDisabled(i) {
        if (!disabledRows) {
            return false
        }
        for (var k = 0; k < disabledRows.length; ++k) {
            if (Number(disabledRows[k]) === i) {
                return true
            }
        }
        return false
    }
    // The next row the keys can light, going `step` (1 or -1) from `from`, round the ends; `from`
    // itself when no other can be lit.
    function stepFrom(from, step) {
        var n = options.length
        var at = from
        for (var k = 0; k < n; ++k) {
            at = at < 0 ? (step > 0 ? 0 : n - 1) : (at + step + n) % n
            if (!rowDisabled(at)) {
                return at
            }
        }
        return from
    }
    function pickLit() {
        if (hoveredIndex >= 0 && !rowDisabled(hoveredIndex)) {
            picked(hoveredIndex)
        }
    }
    readonly property real widest: {
        var w = 0
        for (var i = 0; i < options.length; ++i) {
            w = Math.max(w, metrics.advanceWidth(String(options[i])))
            var note = noteOf(i)
            if (note !== "") {
                w = Math.max(w, noteMetrics.advanceWidth(note))
            }
        }
        return w
    }
    implicitWidth: Math.max(190, Math.ceil(widest) + 27 + 22)
    implicitHeight: col.implicitHeight + 10
    Keys.onUpPressed: hoveredIndex = stepFrom(hoveredIndex, -1)
    Keys.onDownPressed: hoveredIndex = stepFrom(hoveredIndex, 1)
    Keys.onReturnPressed: pickLit()
    Keys.onEnterPressed: pickLit()
    Keys.onSpacePressed: pickLit()

    FontMetrics { id: metrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl }
    FontMetrics { id: noteMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsSmall }
    // A press on the menu's edge or between its rows stops here.
    PressShield { anchors.fill: parent }
    Rectangle {   // shadow
        anchors.fill: parent; radius: Tokens.rCard; color: "black"
        visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
        layer.enabled: visible
        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 40; shadowVerticalOffset: 10 }
        opacity: 0.9
    }
    Glass { anchors.fill: parent; source: root.source; radius: Tokens.rCard; tint: Tokens.glassPanel; downscale: 3; visible: root.source !== null }
    Rectangle { anchors.fill: parent; radius: Tokens.rCard; color: Qt.rgba(0.16, 0.165, 0.19, 0.98); visible: root.source === null; border.width: 1; border.color: Tokens.hairlineStrong }
    Column {
        id: col
        x: 5; y: 5; width: parent.width - 10
        Repeater {
            model: root.options
            Item {
                id: line
                required property int index
                required property var modelData
                readonly property bool off: root.rowDisabled(index)
                readonly property string note: root.noteOf(index)
                readonly property bool hot: index === root.hoveredIndex && !off
                objectName: "menuOption"
                width: col.width; height: note !== "" ? 44 : 28
                Accessible.role: Accessible.MenuItem
                Accessible.name: String(modelData)
                Accessible.description: note
                Rectangle { anchors.fill: parent; radius: 6; color: lineTap.pressed ? Tokens.accentPressed : Tokens.accent; visible: line.hot }
                Icon { x: 7; y: line.note !== "" ? 7 : (parent.height - height) / 2; visible: line.index === root.index; name: "check"; size: 13; strokeWidth: 2.4; color: "white" }
                Column {
                    x: 27; width: parent.width - 27 - 8; anchors.verticalCenter: parent.verticalCenter
                    spacing: 1
                    Txt {
                        objectName: "menuOptionText"
                        width: parent.width
                        text: String(line.modelData); font.pixelSize: Tokens.fsControl
                        color: line.hot ? "white" : line.off ? Tokens.text3 : Tokens.text
                    }
                    Txt {
                        objectName: "menuOptionNote"
                        visible: line.note !== ""
                        width: parent.width
                        text: line.note; font.pixelSize: Tokens.fsSmall
                        color: line.hot ? "white" : Tokens.text3
                    }
                }
                HoverHandler { onHoveredChanged: if (hovered && !line.off) root.hoveredIndex = line.index; cursorShape: line.off ? Qt.ArrowCursor : Qt.PointingHandCursor }
                // It keeps the press it took: the menu's own window would otherwise take it away again.
                // A greyed row takes the press too, so nothing under the menu gets it, and does nothing.
                TapHandler {
                    id: lineTap
                    gesturePolicy: TapHandler.ReleaseWithinBounds
                    grabPermissions: PointerHandler.TakeOverForbidden
                    onTapped: if (!line.off) root.picked(line.index)
                    onPressedChanged: if (line.off) root.greyedHeld = pressed
                }
            }
        }
    }
}
