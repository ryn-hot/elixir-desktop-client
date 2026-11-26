import QtQuick
import QtQuick.Controls
import QtQuick.Effects

// A "…" button that opens a short list of actions under itself.
// items: { id, text, destructive, enabled }. A destructive action is drawn in red; one that is
// not enabled is dimmed and cannot be picked. Picking closes the list and says which (`picked`).
// The list closes on Escape and on a press outside it, and a press on it never reaches what
// lies under it. Up and Down move, Return picks, and the keyboard then goes back to where it was,
// unless what the pick opened has taken it.
//
// The list itself is built the first time it is opened, and kept from then on: most "…"
// buttons (one on every episode row) are never opened at all.
Item {
    id: root
    property var items: []
    property string label: ""              // what the menu is for, for a screen reader
    property string variant: "quiet"       // passed to the button: "onArt" over a picture
    property real size: 28
    property real iconSize: 16
    property color color: Tokens.text2
    property bool tabStop: true
    readonly property bool open: menuLoader.item !== null && menuLoader.item.opened
    // true a moment longer than `open`, while the list fades out
    readonly property bool menuShowing: menuLoader.item !== null && menuLoader.item.visible
    readonly property bool hasKeyboard: button.activeFocus
    readonly property bool hovered: button.hovered
    signal picked(string id)

    function itemEnabled(i) {
        var one = items[i]
        return one !== null && one !== undefined && one.enabled !== false
    }
    function firstEnabled() {
        for (var i = 0; i < items.length; ++i) {
            if (itemEnabled(i)) return i
        }
        return -1
    }
    // Where the keyboard goes when the list closes: the item that had it when the list opened
    // (the button, or a row that opened the list with a key of its own), or nowhere.
    property Item returnTo: null
    function openMenu(from) {
        if (!enabled || items.length === 0) return
        returnTo = from !== undefined && from !== null ? from : (button.activeFocus ? button : null)
        menuLoader.active = true           // builds the list the first time; it stays built
        menuLoader.item.show(returnTo !== null)
    }
    // Before the list was ever opened there is nothing to close.
    function closeMenu() { if (menuLoader.item !== null) menuLoader.item.close() }
    // Whether the keyboard is on nothing that wants it: nowhere, on the window itself, or still
    // inside this list as it fades out.
    function keyboardLeftNowhere() {
        var window = root.Window.window
        var at = window ? window.activeFocusItem : null
        if (at === null || at === undefined) return true
        if (window && at === window.contentItem) return true
        if (at === root.Overlay.overlay) return true
        var panel = menuLoader.item !== null ? menuLoader.item.contentItem : null
        for (var up = at; panel !== null && up !== null && up !== undefined; up = up.parent) {
            if (up === panel || up === panel.parent) return true
        }
        return false
    }
    function takeKeyboard() { button.forceActiveFocus() }

    implicitWidth: size; implicitHeight: size

    IconBtn {
        id: button
        objectName: "moreButton"
        anchors.fill: parent
        icon: "more"; size: root.size; iconSize: root.iconSize; color: root.color
        variant: root.variant
        label: root.label
        tabStop: root.tabStop
        enabled: root.enabled && root.items.length > 0
        Keys.onDownPressed: root.openMenu()
        onClicked: root.open ? root.closeMenu() : root.openMenu()
    }
    Loader {
        id: menuLoader
        active: false
        sourceComponent: Component {
            Popup {
                id: menu
                objectName: "moreMenu"
                parent: root
                // Below the button, its right edge on the button's; above it when there is no room below.
                readonly property real below: root.height + 6
                property bool fitsBelow: true
                // From the keyboard the first action is lit at once; with the pointer nothing is.
                function show(fromKeyboard) {
                    panel.hoveredIndex = fromKeyboard ? root.firstEnabled() : -1
                    var window = root.Window.window
                    fitsBelow = !window || root.mapToItem(null, 0, 0).y + below + panel.implicitHeight <= window.height - 8
                    open()
                }
                x: root.width - width
                y: fitsBelow ? below : -panel.implicitHeight - 6
                width: panel.implicitWidth
                height: panel.implicitHeight
                padding: 0
                margins: 8
                // While the list is open a press belongs to it, as with Select: a press on an action must
                // not also press what lies under it, and a press beside the list only closes it. It
                // closes when that press is let go, so the same press cannot reach what was under it.
                modal: true
                focus: true
                // Only a release outside the list closes it. Select closes on any release the window's
                // overlay hears, and that includes releases on the list itself, so a press on a dimmed
                // action or on the list's edge would close it.
                closePolicy: Popup.CloseOnEscape | Popup.CloseOnReleaseOutside
                // The list fades out after it is closed. If something else took the keyboard meanwhile
                // (a sheet the pick opened), it keeps it; only a keyboard left nowhere is given back.
                onClosed: {
                    var back = root.returnTo
                    root.returnTo = null
                    if (back !== null && root.keyboardLeftNowhere()) back.forceActiveFocus()
                }
                Overlay.modal: PressShield {}
                background: Item {}
                enter: Transition { NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Tokens.dHover } }
                exit: Transition { NumberAnimation { property: "opacity"; from: 1; to: 0; duration: Tokens.dPress } }
                contentItem: Item {
                    id: panel
                    objectName: "morePanel"
                    focus: true
                    property int hoveredIndex: -1
                    readonly property real widest: {
                        // Read again once the measure has its font: the list is built at its
                        // first opening, when the entries are already there and the font may not be.
                        var size = metrics.font.pixelSize, family = metrics.font.family
                        var w = 0
                        for (var i = 0; i < root.items.length; ++i) {
                            w = Math.max(w, metrics.advanceWidth(String(root.items[i].text || "")))
                        }
                        return w
                    }
                    implicitWidth: Math.max(190, Math.ceil(widest) + 24 + 10)
                    implicitHeight: col.implicitHeight + 10
                    Accessible.role: Accessible.PopupMenu
                    Accessible.name: root.label
                    function step(by) {
                        var count = root.items.length
                        var at = hoveredIndex
                        for (var n = 0; n < count; ++n) {
                            at = at < 0 ? (by > 0 ? 0 : count - 1) : (at + by + count) % count
                            if (root.itemEnabled(at)) {
                                hoveredIndex = at
                                return
                            }
                        }
                    }
                    function pick(i) {
                        if (i < 0 || i >= root.items.length || !root.itemEnabled(i)) return
                        var id = String(root.items[i].id)
                        menu.close()
                        // The keyboard goes back before the pick is said, so that a sheet the pick opens
                        // starts from where the person was and gives the keyboard back there.
                        if (root.returnTo !== null) root.returnTo.forceActiveFocus()
                        root.picked(id)
                    }
                    Keys.onUpPressed: step(-1)
                    Keys.onDownPressed: step(1)
                    Keys.onReturnPressed: pick(hoveredIndex)
                    Keys.onEnterPressed: pick(hoveredIndex)
                    Keys.onSpacePressed: pick(hoveredIndex)

                    FontMetrics { id: metrics; font.family: Tokens.fontFamily; font.pixelSize: Tokens.fsControl }
                    // A press on the list's edge, between its lines or on a dimmed line stops here.
                    PressShield { anchors.fill: parent }
                    Rectangle {   // shadow
                        anchors.fill: parent; radius: Tokens.rCard; color: "black"
                        visible: GraphicsInfo.api !== GraphicsInfo.Software      // the shadow needs the graphics card
                        layer.enabled: visible
                        layer.effect: MultiEffect { shadowEnabled: true; shadowColor: "black"; shadowOpacity: 0.55; shadowBlur: 1.0; blurMax: 40; shadowVerticalOffset: 10 }
                        opacity: 0.9
                    }
                    Rectangle { anchors.fill: parent; radius: Tokens.rCard; color: Qt.rgba(0.16, 0.165, 0.19, 0.98); border.width: 1; border.color: Tokens.hairlineStrong }
                    Column {
                        id: col
                        x: 5; y: 5; width: parent.width - 10
                        Repeater {
                            model: root.items
                            Item {
                                id: line
                                required property int index
                                required property var modelData
                                readonly property bool live: root.itemEnabled(index)
                                readonly property bool destructive: modelData.destructive === true
                                readonly property bool hot: live && index === panel.hoveredIndex
                                objectName: "moreOption"
                                width: col.width; height: 28
                                Accessible.role: Accessible.MenuItem
                                Accessible.name: String(modelData.text || "")
                                Accessible.onPressAction: panel.pick(index)
                                Rectangle {
                                    anchors.fill: parent; radius: 6; visible: line.hot
                                    color: line.destructive ? (lineTap.pressed ? Qt.rgba(0.36, 0.05, 0.04, 0.9) : Tokens.red)
                                                            : (lineTap.pressed ? Tokens.accentPressed : Tokens.accent)
                                }
                                Txt {
                                    objectName: "moreOptionText"
                                    x: 12; width: parent.width - 24; anchors.verticalCenter: parent.verticalCenter
                                    text: String(line.modelData.text || ""); font.pixelSize: Tokens.fsControl
                                    opacity: line.live ? 1 : 0.4
                                    color: line.hot ? "white" : line.destructive ? Tokens.redText : Tokens.text
                                }
                                HoverHandler {
                                    enabled: line.live
                                    cursorShape: Qt.PointingHandCursor
                                    onHoveredChanged: if (hovered) panel.hoveredIndex = line.index
                                }
                                // It keeps the press it took: the list's own window would otherwise take it away again.
                                // A dimmed line takes its press too and does nothing with it.
                                TapHandler {
                                    id: lineTap
                                    gesturePolicy: TapHandler.ReleaseWithinBounds
                                    grabPermissions: PointerHandler.TakeOverForbidden
                                    onTapped: panel.pick(line.index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
