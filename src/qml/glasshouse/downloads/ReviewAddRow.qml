import QtQuick
import QtQuick.Shapes
import ".."

// One thing the chosen download is meant to add: an episode, or the movie. A green tick and the
// file chosen for it, or a dashed ring, "No file chosen" and a small picker of the ticked files.
// An episode that has a file gets a small picker to change it ("No file" first, which takes this
// one episode's file away and leaves the file's other episodes) only when that does something
// the file's own picker cannot: another ticked file could be chosen, or its file is given to more
// than one episode. So a film with one file has none. The pickers never change themselves: a pick asks the
// store, and its words under the row say when the store refused it.
Item {
    id: root
    objectName: "reviewAddRow"
    property Item store: null               // the ReviewStore
    property string targetId: ""
    property string title: ""
    property string fileId: ""
    property string fileWords: ""
    property string refusedWords: ""
    property bool last: false
    property bool locked: false
    property int revision: 0
    readonly property bool covered: fileId !== ""
    readonly property bool refused: refusedWords !== ""
    readonly property var options: {
        root.revision
        var picks = store !== null && !covered ? store.fileChoices(targetId) : []
        return picks.map(function(one) { return { value: one.id, label: one.text } })
    }
    // The other ticked files this episode could have instead of its own.
    readonly property var others: {
        root.revision
        if (store === null || !covered) return []
        return store.fileChoices(targetId).filter(function(one) { return one.id !== root.fileId })
    }
    // Its file is given to other episodes too.
    readonly property bool shared: {
        root.revision
        if (store === null || !covered) return false
        var at = store.files.indexOfKey(fileId)
        return at >= 0 && Number(store.files.get(at).moreTargets || 0) > 0
    }
    readonly property bool canChange: covered && (others.length > 0 || shared)
    // For an episode that has a file: "No file", then the other ticked files.
    readonly property var changes: canChange
        ? [{ value: "", label: "No file" }].concat(others.map(function(one) { return { value: one.id, label: one.text } }))
        : []

    implicitWidth: 796
    implicitHeight: 48 + (refused ? 20 : 0)
    height: implicitHeight
    Accessible.role: Accessible.Grouping
    Accessible.name: title + ", " + fileWords

    Item {
        x: 18; y: 24 - 11; width: 22; height: 22
        Loader {
            active: root.covered
            visible: active
            anchors.fill: parent
            sourceComponent: Rectangle {
                objectName: "reviewAddTick"
                radius: 11; color: Tokens.green
                Icon { anchors.centerIn: parent; name: "check"; size: 14; strokeWidth: 3.0; color: "#04260E" }
            }
        }
        Loader {
            active: !root.covered
            visible: active
            anchors.fill: parent
            sourceComponent: Shape {
                objectName: "reviewAddRing"
                Component.onCompleted: if (Shape.CurveRenderer !== undefined) preferredRendererType = Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(1, 1, 1, 0.36); strokeWidth: 1.6; fillColor: "transparent"
                    strokeStyle: ShapePath.DashLine; dashPattern: [2, 2.2]; capStyle: ShapePath.FlatCap
                    PathAngleArc { centerX: 11; centerY: 11; radiusX: 10.2; radiusY: 10.2; startAngle: 0; sweepAngle: 360 }
                }
            }
        }
    }
    Txt {
        objectName: "reviewAddTitle"
        x: 50; y: 24 - height / 2
        width: Math.min(implicitWidth, Math.max(120, fileText.x - 50 - 16))
        text: root.title; font.pixelSize: Tokens.fsBody; font.weight: Font.Medium
        color: root.covered ? Tokens.text : Tokens.text2
    }
    Row {
        id: fileText
        x: parent.width - 18 - width; y: 24 - height / 2
        spacing: 10
        Txt {
            objectName: "reviewAddFile"
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, Math.max(80, root.width * 0.48 - (pickSlot.active ? 160 : changeSlot.active ? 120 : 0)))
            horizontalAlignment: Text.AlignRight
            text: root.fileWords; elide: Text.ElideMiddle
            font.pixelSize: Tokens.fsSmall; color: Tokens.text3
        }
        Loader {
            id: pickSlot
            active: !root.covered && root.options.length > 0
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            width: active ? 150 : 0; height: 26
            sourceComponent: Select {
                objectName: "reviewAddPicker"
                options: root.options
                value: undefined
                placeholder: "Choose a file…"
                label: "File for " + root.title
                enabled: !root.locked
                onPicked: function(value) { if (root.store !== null) root.store.setFile(root.targetId, value) }
            }
        }
        Loader {
            id: changeSlot
            active: root.canChange
            visible: active
            anchors.verticalCenter: parent.verticalCenter
            width: active ? 110 : 0; height: 26
            sourceComponent: Select {
                objectName: "reviewAddChange"
                options: root.changes
                value: undefined
                placeholder: "Change…"
                label: "File for " + root.title
                enabled: !root.locked
                onPicked: function(value) { if (root.store !== null) root.store.setFile(root.targetId, value) }
            }
        }
    }
    Loader {
        active: root.refused
        visible: active
        x: 50; y: 44; width: parent.width - 50 - 18
        sourceComponent: Row {
            spacing: 6
            Icon { name: "warning"; size: 12; strokeWidth: 2.2; color: Tokens.orange; anchors.verticalCenter: parent.verticalCenter }
            Txt {
                objectName: "reviewAddRefused"
                width: parent.width - 18
                text: root.refusedWords; font.pixelSize: Tokens.fsSmall; color: "#FFB340"
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    Rectangle {
        visible: !root.last
        x: 50; width: parent.width - 50 - 18; height: 1; anchors.bottom: parent.bottom; color: Tokens.hairline
    }
}
