import QtQuick

// Checkbox (radio: false) or radio button (radio: true), with its label. Like the switch it
// shows what is true and does not tick itself: a tap asks (`asked`), and the tick follows
// `checked`. Tab reaches it; Space, Return and Enter ask.
Item {
    id: root
    property string text: ""
    property bool checked: false
    property bool radio: false
    property bool busy: false
    property bool hovered: hover.hovered
    property bool pressed: tap.pressed
    readonly property bool live: enabled && !busy
    signal asked(bool wanted)
    implicitHeight: 22
    implicitWidth: box.width + (text !== "" ? 8 + Math.ceil(label.implicitWidth) : 0)
    opacity: enabled ? 1 : 0.4
    activeFocusOnTab: true
    Accessible.role: radio ? Accessible.RadioButton : Accessible.CheckBox
    Accessible.name: text
    Accessible.checkable: true
    Accessible.checked: checked
    Accessible.onPressAction: want()
    Accessible.onToggleAction: want()
    function want() { if (live && !(radio && checked)) asked(radio ? true : !checked) }
    Keys.onSpacePressed: function(event) { keyPressed(event) }
    Keys.onReturnPressed: function(event) { keyPressed(event) }
    Keys.onEnterPressed: function(event) { keyPressed(event) }
    // Return, Enter and Space ask once per press, as every button of the kit. A held key asks
    // nothing more: neither the presses the keyboard marks as its repeats, nor a second press of
    // the key that is still down (its release not come). The release, or the keyboard going
    // elsewhere, ends the hold; a release goes on to whatever else listens.
    function keyPressed(event) {
        event.accepted = true
        if (event.isAutoRepeat || (held.key !== 0 && event.key === held.key)) {
            return
        }
        held.key = event.key
        want()
    }
    QtObject { id: held; property int key: 0 }
    Keys.onReleased: function(event) {
        if (!event.isAutoRepeat && event.key === held.key) {
            held.key = 0
        }
        event.accepted = false
    }
    onActiveFocusChanged: if (!activeFocus) held.key = 0
    Rectangle {
        visible: root.activeFocus
        x: -3; y: box.y - 3; width: box.width + 6; height: box.height + 6; radius: root.radio ? 12 : 8
        color: "transparent"; border.width: 3; border.color: Qt.rgba(0.04, 0.52, 1.0, 0.6)
    }
    Rectangle {
        id: box
        width: 18; height: 18; radius: root.radio ? 9 : 5
        anchors.verticalCenter: parent.verticalCenter
        color: root.checked ? (root.hovered && root.live ? Tokens.accentHover : Tokens.accent) : (root.hovered && root.live ? Qt.rgba(1, 1, 1, 0.18) : Qt.rgba(1, 1, 1, 0.10))
        border.width: 1; border.color: root.checked ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(1, 1, 1, 0.24)
        scale: root.pressed && root.live ? 0.92 : 1
        Behavior on color { ColorAnimation { duration: Tokens.dHover; easing.type: Tokens.ease } }
        Behavior on scale { NumberAnimation { duration: Tokens.dPress; easing.type: Tokens.ease } }
        Icon { visible: root.checked && !root.radio; anchors.centerIn: parent; name: "check"; size: 13; strokeWidth: 2.8; color: "white" }
        Rectangle { visible: root.checked && root.radio; anchors.centerIn: parent; width: 7; height: 7; radius: 3.5; color: "white" }
    }
    Txt {
        id: label
        objectName: "checkLabel"
        anchors.left: box.right; anchors.leftMargin: 8; anchors.verticalCenter: parent.verticalCenter
        width: Math.max(0, root.width - box.width - 8)
        text: root.text; font.pixelSize: Tokens.fsControl
    }
    HoverHandler { id: hover; enabled: root.enabled; cursorShape: root.live ? Qt.PointingHandCursor : Qt.ArrowCursor }
    TapHandler { id: tap; enabled: root.live; gesturePolicy: TapHandler.ReleaseWithinBounds; onTapped: root.want() }
}
