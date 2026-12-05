import QtQuick
import QtTest
import Elixir 1.0
import "../../src/qml/components" as Components

// The small shared button that the page for fixing problems uses: it is pushed in while held and
// answers a click, and its busy and disabled looks change nothing else about it.
TestCase {
    id: testCase
    name: "IconButton"
    when: windowShown

    property int clicks: 0

    Window {
        id: testWindow
        width: 480
        height: 360
        visible: true

        Item {
            id: host
            anchors.fill: parent
        }
    }

    Component {
        id: iconButtonComponent
        Components.IconButton {
            x: 40
            y: 120
            label: "Back"
            onClicked: testCase.clicks += 1
        }
    }

    function init() {
        clicks = 0
    }

    // The parts of the button, as it declares them: the body is the background, and the rare
    // looks (ring, spinner, tick) are made the first time one of them is wanted and kept from
    // then on.
    function body(button) { return button.background }
    function shown(button, part) {
        return button.rareLooks !== null && button.rareLooks[part].visible
    }

    function test_icon_button() {
        const button = createTemporaryObject(iconButtonComponent, host, {})
        verify(button)
        compare(button.text, "Back")
        const width = button.width
        mousePress(button)
        tryCompare(button, "down", true)
        tryVerify(function() { return body(button).scale < 0.95 })
        verify(Qt.colorEqual(body(button).color, Theme.surfacePressed))
        compare(button.width, width)
        mouseRelease(button)
        tryCompare(button, "down", false)
        compare(clicks, 1)

        button.busy = true
        compare(button.text, "Back")
        compare(button.width, width)
        compare(button.contentItem.opacity, 0.0)
        compare(shown(button, "spinner"), true)
        button.busy = false

        button.enabled = false
        compare(body(button).opacity, 0.45)
        // Working keeps its look even when the screen has disabled the button meanwhile.
        button.busy = true
        compare(body(button).opacity, 1.0)
        compare(button.enabled, false)
    }
}
