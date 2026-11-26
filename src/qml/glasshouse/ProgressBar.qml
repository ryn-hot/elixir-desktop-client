import QtQuick

// Thin progress bar. `indeterminate` shows a travelling highlight for "working, no number yet".
Item {
    id: root
    property real value: 0
    property color color: Tokens.accent
    property color trackColor: Qt.rgba(1, 1, 1, 0.14)
    property bool indeterminate: false
    property real sweep: 0.36
    implicitHeight: 4; implicitWidth: 160
    Rectangle { anchors.fill: parent; radius: height / 2; color: root.trackColor }
    Rectangle {
        visible: !root.indeterminate && root.value > 0
        height: parent.height; radius: height / 2; color: root.color
        width: Math.max(height, parent.width * Math.min(1, Math.max(0, root.value)))
        Behavior on width { NumberAnimation { duration: Tokens.dPage; easing.type: Tokens.ease } }
    }
    Item {
        visible: root.indeterminate
        anchors.fill: parent; clip: true
        Rectangle {
            id: runner
            width: parent.width * 0.34; height: parent.height; radius: height / 2
            x: (parent.width + width) * root.sweep - width
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0.0; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0) }
                GradientStop { position: 0.6; color: root.color }
                GradientStop { position: 1.0; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.2) }
            }
        }
    }
}
