import QtQuick
import QtTest
import Elixir 1.0
import "../../src/qml/components" as Components

// The two shared buttons answer the pointer and the keyboard, and their busy and done looks
// change nothing else about them.
TestCase {
    id: testCase
    name: "SharedButtons"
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
        id: actionButtonComponent
        Components.ActionButton {
            x: 40
            y: 40
            text: "Save choices"
            onClicked: testCase.clicks += 1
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

    // The parts of a button, as the components declare them: the body is the background, and
    // the rare looks (shadow, ring, spinner, tick) are made the first time one of them is
    // wanted and kept from then on.
    function body(button) { return button.background }
    function shown(button, part) {
        return button.rareLooks !== null && button.rareLooks[part].visible
    }

    function activate() {
        testWindow.requestActivate()
        tryCompare(testWindow, "active", true)
    }

    function test_brand_colour_is_the_blue() {
        verify(Qt.colorEqual(Theme.accent, "#0A84FF"))
        verify(Qt.colorEqual(Theme.textOnAccent, "#FFFFFF"))
        verify(Theme.accentPressed.hslLightness < Theme.accent.hslLightness)
        verify(Theme.accentHover.hslLightness > Theme.accent.hslLightness)
    }

    function test_variants_data() {
        return [
            { tag: "secondary", variant: "secondary", fill: Theme.surfaceRaised, pressed: Theme.surfacePressed },
            { tag: "primary", variant: "primary", fill: Theme.accent, pressed: Theme.accentPressed },
            { tag: "danger", variant: "danger", fill: "#5A292B", pressed: "#431E20" },
            { tag: "ghost", variant: "ghost", fill: "transparent", pressed: Theme.surfacePressed }
        ]
    }

    function test_variants(data) {
        const button = createTemporaryObject(actionButtonComponent, host, { variant: data.variant })
        verify(button)
        compare(button.variant, data.variant)
        compare(button.text, "Save choices")
        verify(Qt.colorEqual(body(button).color, data.fill))
        verify(Qt.colorEqual(button.inkColour, data.variant === "primary" ? Theme.textOnAccent : Theme.textPrimary))
        // A button that has not been used carries none of the rare looks.
        compare(button.rareLooks, null)
        compare(body(button).children.length, 0)

        // Held down, the fill turns to the variant's pushed-in colour and a shadow appears.
        mousePress(button)
        verify(Qt.colorEqual(body(button).color, data.pressed))
        compare(shown(button, "shadow"), true)
        mouseRelease(button)
        verify(Qt.colorEqual(body(button).color, data.fill))
        compare(shown(button, "shadow"), false)
        compare(clicks, 1)
    }

    function test_press_pushes_the_button_in_and_release_clicks_once() {
        const button = createTemporaryObject(actionButtonComponent, host, { variant: "primary" })
        const width = button.width
        const height = button.height
        compare(body(button).scale, 1.0)
        mousePress(button)
        tryCompare(button, "down", true)
        tryVerify(function() { return body(button).scale < 0.98 })
        compare(button.width, width)
        compare(button.height, height)
        compare(clicks, 0)
        mouseRelease(button)
        tryCompare(button, "down", false)
        tryCompare(body(button), "scale", 1.0)
        compare(clicks, 1)
    }

    function test_pointer_lights_the_button() {
        // Without a real screen Qt switches hover effects off, so the test asks for them.
        const button = createTemporaryObject(actionButtonComponent, host, { hoverEnabled: true })
        verify(Qt.colorEqual(body(button).color, Theme.surfaceRaised))
        mouseMove(button, button.width / 2, button.height / 2)
        tryCompare(button, "hovered", true)
        verify(Qt.colorEqual(body(button).color, Theme.surfaceHover))
        mouseMove(host, 2, 2)
        tryCompare(button, "hovered", false)
        verify(Qt.colorEqual(body(button).color, Theme.surfaceRaised))

        const small = createTemporaryObject(iconButtonComponent, host, { hoverEnabled: true })
        mouseMove(small, small.width / 2, small.height / 2)
        tryCompare(small, "hovered", true)
        verify(Qt.colorEqual(body(small).color, Theme.surfaceHover))
        mouseMove(host, 2, 2)
        tryCompare(small, "hovered", false)
        verify(Qt.colorEqual(body(small).color, Theme.backgroundCard))
    }

    function test_busy_and_done_are_looks_only() {
        const button = createTemporaryObject(actionButtonComponent, host, { variant: "primary" })
        const width = button.implicitWidth
        const height = button.implicitHeight

        button.busy = true
        compare(button.text, "Save choices")
        compare(button.enabled, true)
        compare(button.implicitWidth, width)
        compare(button.implicitHeight, height)
        compare(button.contentItem.opacity, 0.0)
        compare(shown(button, "spinner"), true)
        compare(shown(button, "tick"), false)
        // The button does not decide what a click does; its screen does.
        mouseClick(button)
        compare(clicks, 1)
        // A busy button is not pushed in by a press.
        mousePress(button)
        compare(button.down, true)
        wait(120)
        compare(body(button).scale, 1.0)
        verify(Qt.colorEqual(body(button).color, Theme.accent))
        compare(shown(button, "shadow"), false)
        mouseRelease(button)

        button.busy = false
        button.done = true
        compare(button.text, "Save choices")
        compare(button.implicitWidth, width)
        compare(button.contentItem.opacity, 0.0)
        compare(shown(button, "tick"), true)
        compare(shown(button, "spinner"), false)
        verify(Qt.colorEqual(body(button).color, Theme.success))

        button.done = false
        compare(button.contentItem.opacity, 1.0)
        compare(shown(button, "tick"), false)
        compare(shown(button, "spinner"), false)
        verify(Qt.colorEqual(body(button).color, Theme.accent))

        // On an ordinary button the fill stays as it is; only the tick is green.
        const ordinary = createTemporaryObject(actionButtonComponent, host, { y: 100 })
        ordinary.done = true
        verify(Qt.colorEqual(body(ordinary).color, Theme.surfaceRaised))
        verify(Qt.colorEqual(ordinary.rareLooks.tick.ink, Theme.success))
        compare(ordinary.contentItem.opacity, 0.0)
    }

    function test_busy_keeps_its_colours_while_disabled() {
        const button = createTemporaryObject(actionButtonComponent, host, { variant: "primary" })
        button.enabled = false
        verify(Qt.colorEqual(body(button).color, Theme.surface))
        compare(body(button).opacity, 0.55)
        verify(Qt.colorEqual(button.inkColour, Theme.textMuted))
        button.busy = true
        verify(Qt.colorEqual(body(button).color, Theme.accent))
        compare(body(button).opacity, 1.0)
        compare(button.enabled, false)
    }

    function test_keyboard_focus_shows_and_space_clicks() {
        // The ring is for focus that arrived by keyboard, so the test tabs from button to button.
        const first = createTemporaryObject(actionButtonComponent, host, {})
        const main = createTemporaryObject(actionButtonComponent, host, { y: 100, variant: "primary" })
        const third = createTemporaryObject(actionButtonComponent, host, { y: 160 })
        activate()
        first.forceActiveFocus()
        tryCompare(first, "activeFocus", true)
        compare(shown(main, "ring"), false)
        keyClick(Qt.Key_Tab)
        tryCompare(main, "visualFocus", true)
        compare(shown(main, "ring"), true)
        compare(shown(first, "ring"), false)
        // On the blue main button the ring is white, so that it shows.
        verify(Qt.colorEqual(main.rareLooks.ring.border.color, Theme.textOnAccent))
        keyClick(Qt.Key_Space)
        compare(clicks, 1)

        keyClick(Qt.Key_Tab)
        tryCompare(third, "visualFocus", true)
        compare(shown(main, "ring"), false)
        verify(Qt.colorEqual(third.rareLooks.ring.border.color, Theme.focusRing))

        // Focus that arrives by a click shows no ring. On a Mac a click gives a button no
        // focus at all, so this button is told to take it, as buttons do elsewhere.
        const clicked = createTemporaryObject(actionButtonComponent, host, { y: 220, focusPolicy: Qt.StrongFocus })
        mouseClick(clicked)
        tryCompare(clicked, "activeFocus", true)
        compare(clicked.visualFocus, false)
        compare(shown(clicked, "ring"), false)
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
