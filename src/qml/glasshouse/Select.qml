import QtQuick
import QtQuick.Controls

// Pop-up button: shows the choice that is true now and opens a menu of the others.
// options: strings, or { value, label }. It does not change itself: picking another option
// asks for it (`picked`), and the button follows `value`. A value that is none of the options
// shows `placeholder`. Tab reaches it; Space, Return, Enter and Down open the menu, Escape
// closes it. `notes` (a quiet line under each option) and `disabledRows` (options that cannot be
// picked, by their places) are handed to the menu as they are. `menuEdge` "left" opens the menu
// from the button's left edge, growing to the right, where the button stands at the left of a
// page; `keyboardBack` gives the button the keyboard whenever its menu closes, also after the
// pointer. Left as they are, the menu opens from the button's right edge and only someone
// working from the keyboard is put back on the button. A menu opened and closed with the pointer
// alone leaves the button holding the keyboard the way a click does, with no ring drawn; a key
// used on the button or in its menu draws the ring again.
Item {
    id: root
    property var options: []
    property var notes: []
    property var disabledRows: []
    property var value: undefined
    property string placeholder: ""
    property bool busy: false
    property string label: ""             // what the choice is for, for a screen reader
    property string menuEdge: "right"     // the button's edge the menu lines up with: "right" or "left"
    property bool keyboardBack: false     // the button takes the keyboard whenever its menu closes
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    readonly property bool open: menu.opened
    readonly property bool menuShowing: menu.visible      // true a moment longer than `open`, while the menu fades out
    readonly property bool live: enabled && !busy
    signal picked(var value)

    function optionValue(option) {
        return option !== null && typeof option === "object" ? option.value : option
    }
    function optionLabel(option) {
        if (option !== null && typeof option === "object") {
            return String(option.label !== undefined ? option.label : option.value)
        }
        return String(option)
    }
    function indexOfValue(wanted) {
        for (var i = 0; i < options.length; ++i) {
            if (String(optionValue(options[i])) === String(wanted)) {
                return i
            }
        }
        return -1
    }
    readonly property int current: value === undefined || value === null ? -1 : indexOfValue(value)
    readonly property string shown: current >= 0 ? optionLabel(options[current]) : placeholder
    readonly property var labels: {
        var out = []
        for (var i = 0; i < options.length; ++i) {
            out.push(optionLabel(options[i]))
        }
        return out
    }
    property bool hadKeyboard: false      // the button had the keyboard when its menu opened
    // True from a menu opened with the pointer until a key is used on the button or in the menu,
    // or the keyboard leaves the button: while it is true the ring is not drawn.
    property bool pointerOnly: false
    property bool openingByPointer: false
    readonly property bool ringShown: activeFocus && !open && !pointerOnly
    function openMenu() {
        var byPointer = openingByPointer
        openingByPointer = false
        if (live && options.length > 0) {
            hadKeyboard = activeFocus
            panel.hoveredIndex = current
            var window = root.Window.window
            menu.fitsBelow = !window || root.mapToItem(null, 0, 0).y + menu.below + panel.implicitHeight <= window.height - 8
            menu.open()
            pointerOnly = byPointer
        }
    }
    function closeMenu() { menu.close() }

    implicitHeight: 32
    implicitWidth: Math.round(Math.min(280, Math.max(84, shownMetrics.advanceWidth(shown))) + 12 + 34)
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    Accessible.role: Accessible.ComboBox
    Accessible.name: label !== "" ? label + ", " + shown : shown
    Accessible.onPressAction: openMenu()
    Keys.onSpacePressed: openMenu()
    Keys.onReturnPressed: openMenu()
    Keys.onEnterPressed: openMenu()
    Keys.onDownPressed: openMenu()
    Keys.onPressed: function(event) { root.pointerOnly = false; event.accepted = false }
    onActiveFocusChanged: if (!activeFocus && !menu.visible) pointerOnly = false

    FontMetrics { id: shownMetrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium }
    Rectangle {
        objectName: "selectRing"
        visible: root.ringShown
        anchors.fill: parent; anchors.margins: -3; radius: Tokens.rControl + 3
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        anchors.fill: parent; radius: Tokens.rControl
        color: (root.pressed && root.live) || root.open ? Tokens.fillPressed : root.hovered && root.live ? Tokens.fillHover : Tokens.fill
        border.width: 1; border.color: Qt.rgba(1, 1, 1, 0.08)
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
    }
    Txt {
        objectName: "selectValue"
        x: 12; anchors.verticalCenter: parent.verticalCenter
        width: root.width - 46
        text: root.shown; font.pixelSize: Tokens.fsControl; font.weight: Font.Medium
        color: root.current >= 0 ? Tokens.text : Tokens.text2
    }
    // up / down chevrons: the pop-up button mark
    Item {
        width: 18; height: 20
        anchors.right: parent.right; anchors.rightMargin: 7; anchors.verticalCenter: parent.verticalCenter
        Rectangle { anchors.fill: parent; radius: 5; color: Tokens.accent }
        Icon { x: 4; y: 1; name: "chevron-up"; size: 10; strokeWidth: 3.0; color: "white" }
        Icon { x: 4; y: 9; name: "chevron-down"; size: 10; strokeWidth: 3.0; color: "white" }
    }
    Popup {
        id: menu
        objectName: "selectMenu"
        // Below the button, its right edge on the button's (or its left edge, with `menuEdge`
        // "left"); above it when there is no room below. Which, is worked out each time the menu
        // opens: the page may have been scrolled since the last time.
        readonly property real below: root.height + 6
        property bool fitsBelow: true
        x: root.menuEdge === "left" ? 0 : root.width - width
        y: fitsBelow ? below : -panel.implicitHeight - 6
        width: Math.max(root.width, panel.implicitWidth)
        height: panel.implicitHeight
        padding: 0
        margins: 8                          // a tall menu in a short window is kept inside the window
        // While the menu is open a click belongs to the menu. Without this, a click on an
        // option would also press whatever lies under the menu, and a click beside the menu
        // would both close it and press what was clicked.
        modal: true
        focus: true
        // Nothing is dimmed, but while the menu is open the window behind it takes no presses:
        // a click there closes the menu and does nothing else. The menu closes when the button
        // is let go, not when it goes down: closed any sooner (by its close policy, or on the
        // press) it would let that same press through to whatever was under the pointer.
        closePolicy: Popup.CloseOnEscape
        // Someone working from the keyboard is put back on the button, not left nowhere.
        // Left without the keyboard, the button draws its ring when the keyboard reaches it later.
        onClosed: {
            if (root.hadKeyboard || root.keyboardBack) {
                root.forceActiveFocus()
            } else {
                root.pointerOnly = false
            }
        }
        Overlay.modal: PressShield {}
        // A release that ends a press on a greyed option chose nothing, and leaves the menu open.
        Overlay.onReleased: if (!panel.greyedHeld) menu.close()
        background: Item {}
        enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
        exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
        contentItem: MenuPanel {
            id: panel
            objectName: "selectPanel"
            focus: true
            options: root.labels
            notes: root.notes
            disabledRows: root.disabledRows
            index: root.current
            // a key used in the menu draws the ring when the menu closes; the menu's own handling
            // of each key is unchanged
            Keys.onUpPressed: root.pointerOnly = false
            Keys.onDownPressed: root.pointerOnly = false
            Keys.onReturnPressed: root.pointerOnly = false
            Keys.onEnterPressed: root.pointerOnly = false
            Keys.onSpacePressed: root.pointerOnly = false
            Keys.onPressed: function(event) { root.pointerOnly = false; event.accepted = false }
            onPicked: function(i) {
                var wanted = root.optionValue(root.options[i])
                menu.close()
                if (i !== root.current) {
                    root.picked(wanted)
                }
            }
        }
    }
    HoverHandler { id: hover; enabled: root.enabled; cursorShape: root.live ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: { if (root.open) { root.closeMenu() } else { root.openingByPointer = true; root.openMenu() } } }
}
