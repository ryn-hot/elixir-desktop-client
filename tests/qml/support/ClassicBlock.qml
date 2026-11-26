import QtQuick

// Stands in for a classic block that the rebuilt Settings screen keeps as it is (the add-on
// store's connection, the Live TV protection). A test of the new screen hands this in, so that
// the real classic block and everything it asks of the client stay out of the test.
Item {
    objectName: "classicBlockStandIn"
    readonly property bool canManage: true
    implicitHeight: 60
    height: implicitHeight
}
