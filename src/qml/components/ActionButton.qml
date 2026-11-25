import QtQuick 6.5
import QtQuick.Controls 6.5
import QtQuick.Layouts 6.5
import Elixir 1.0

// The shared push button. variant: "secondary" (default), "primary", "danger", "ghost".
//
// It answers the pointer and the keyboard: it lights up under the pointer, is pushed in while
// held (the fill darkens and the body shrinks a little, the words stay put), and shows a ring
// when it has keyboard focus.
//
// There are many of these on a screen, so an idle one is kept as light as the plain button it
// replaced: the fill changes colour at once, and everything rare (the push-in animation, the
// shadow, the ring, the spinner and the tick) is made the first time it is wanted, not before.
//
// busy and done are looks only. A spinner, or a tick, takes the place of the words while an
// action runs, or just after it worked. They never change text, enabled, size or what a click
// does, so the screen that sets busy is the one that must ignore further clicks.
Button {
    id: root
    property string variant: "secondary"
    property string iconSource: ""
    property bool compact: false
    property bool busy: false
    property bool done: false

    // A button that is busy or has just finished keeps its colours, even if its screen has
    // disabled it for the duration.
    readonly property bool keepsColour: enabled || busy || done
    // Hover and press show only on a button that would act on a click.
    readonly property bool answersPointer: enabled && !busy && !done
    readonly property color inkColour: variant !== "primary" ? Theme.textPrimary
                                      : (!keepsColour ? Theme.textMuted : (done ? "#04260E" : Theme.textOnAccent))
    // The rare looks, made on first need and then kept.
    property Item rareLooks: null
    readonly property bool wantsRareLooks: (down && answersPointer) || visualFocus || busy || done
    onWantsRareLooksChanged: if (wantsRareLooks && !rareLooks) rareLooks = rareLooksComponent.createObject(root)

    implicitHeight: compact ? 32 : 38
    implicitWidth: Math.max(compact ? 80 : 104, contentRow.implicitWidth + leftPadding + rightPadding)
    leftPadding: compact ? 12 : 16
    rightPadding: compact ? 12 : 16
    topPadding: 0
    bottomPadding: 0

    function baseColor() {
        if (!keepsColour) return Theme.surface
        if (variant === "primary") return done ? Theme.success : Theme.accent
        if (variant === "danger") return "#5A292B"
        if (variant === "ghost") return "transparent"
        return Theme.surfaceRaised
    }

    function hoverFill() {
        if (variant === "primary") return Theme.accentHover
        if (variant === "danger") return "#7A3434"
        return Theme.surfaceHover
    }

    function pressedFill() {
        if (variant === "primary") return Theme.accentPressed
        if (variant === "danger") return "#431E20"
        return Theme.surfacePressed
    }

    function fillColour() {
        if (answersPointer && down) return pressedFill()
        if (answersPointer && hovered) return hoverFill()
        return baseColor()
    }

    function edgeColour() {
        if (variant === "primary") return "transparent"
        return variant === "danger" ? "#A65353" : Theme.borderSubtle
    }

    background: Rectangle {
        id: body
        radius: Theme.radius6
        color: root.fillColour()
        border.color: root.edgeColour()
        opacity: root.keepsColour ? 1.0 : 0.55
    }

    contentItem: RowLayout {
        id: contentRow
        spacing: 8

        Image {
            source: root.iconSource
            sourceSize.width: 16
            sourceSize.height: 16
            Layout.preferredWidth: root.iconSource === "" ? 0 : 16
            Layout.preferredHeight: 16
            visible: root.iconSource !== ""
            opacity: root.enabled ? 0.95 : 0.45
        }

        Label {
            text: root.text
            color: root.inkColour
            font.family: Theme.fontBody
            font.pixelSize: root.compact ? 12 : 13
            font.weight: root.variant === "primary" ? Font.DemiBold : Font.Normal
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            elide: Text.ElideRight
            Layout.fillWidth: true
        }
    }

    Component {
        id: rareLooksComponent
        Item {
            id: looks
            anchors.fill: parent
            readonly property real size: root.compact ? 14 : 16
            readonly property bool pushed: root.down && root.answersPointer
            readonly property alias shadow: shadow
            readonly property alias ring: ring
            readonly property alias spinner: spinner
            readonly property alias tick: tick

            // Pushed in: the body shrinks a little and springs back when let go.
            function applyPush() {
                push.to = pushed ? 0.97 : 1.0
                push.restart()
            }
            onPushedChanged: applyPush()
            Component.onCompleted: if (pushed) applyPush()
            NumberAnimation {
                id: push
                target: body
                property: "scale"
                duration: 80
                easing.type: Easing.OutCubic
            }
            // The words dim while pushed in, and give way to the spinner or the tick.
            Binding {
                target: contentRow
                property: "opacity"
                value: root.busy || root.done ? 0.0 : (looks.pushed ? 0.82 : 1.0)
            }

            // Pushed in: a shadow falls inside the top edge. It shrinks with the body.
            Rectangle {
                id: shadow
                anchors.fill: parent
                radius: Theme.radius6
                scale: body.scale
                visible: looks.pushed
                gradient: Gradient {
                    GradientStop { position: 0.0; color: "#47000000" }
                    GradientStop { position: 0.5; color: "#00000000" }
                }
            }

            // Keyboard focus. Drawn inside the edge so that nothing around the button clips
            // it. On the blue main button a light-blue ring would hardly show, so it is white.
            Rectangle {
                id: ring
                anchors.fill: parent
                radius: Theme.radius6
                color: "transparent"
                border.width: 2
                border.color: root.variant === "primary" ? Theme.textOnAccent : Theme.focusRing
                visible: root.visualFocus
            }

            // Working: a faint ring with a bright quarter travelling round it.
            Item {
                id: spinner
                anchors.centerIn: parent
                width: looks.size
                height: looks.size
                visible: root.busy
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: "transparent"
                    border.width: 2
                    border.color: Qt.rgba(root.inkColour.r, root.inkColour.g, root.inkColour.b, 0.28)
                }
                Item {
                    x: looks.size / 2
                    width: looks.size / 2
                    height: looks.size / 2
                    clip: true
                    Rectangle {
                        x: -looks.size / 2
                        width: looks.size
                        height: looks.size
                        radius: width / 2
                        color: "transparent"
                        border.width: 2
                        border.color: root.inkColour
                    }
                }
                RotationAnimator on rotation {
                    from: 0
                    to: 360
                    duration: 800
                    loops: Animation.Infinite
                    running: spinner.visible
                }
            }

            // Worked: a tick.
            Item {
                id: tick
                readonly property color ink: root.variant === "primary" ? root.inkColour : Theme.success
                anchors.centerIn: parent
                width: looks.size
                height: looks.size
                visible: root.done && !root.busy
                Rectangle {
                    x: looks.size * 0.16
                    y: looks.size * 0.54 - 1
                    width: looks.size * 0.36
                    height: 2
                    radius: 1
                    color: tick.ink
                    antialiasing: true
                    transformOrigin: Item.Left
                    rotation: 44
                }
                Rectangle {
                    x: looks.size * 0.40
                    y: looks.size * 0.80 - 1
                    width: looks.size * 0.68
                    height: 2
                    radius: 1
                    color: tick.ink
                    antialiasing: true
                    transformOrigin: Item.Left
                    rotation: -51
                }
            }
        }
    }
}
