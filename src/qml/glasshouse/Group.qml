import QtQuick

// Inset grouped list: a quiet rounded surface that holds rows, divided by hairlines.
Rectangle {
    id: root
    default property alias content: col.data
    readonly property alias rows: col.children
    radius: Tokens.rGroup
    color: Tokens.group
    border.width: 1; border.color: Tokens.groupBorder
    implicitHeight: col.implicitHeight
    height: implicitHeight
    Column { id: col; width: parent.width }
}
