import QtQuick
import ".."

// A run of sections that belong together, kept in a file of their own so that a long group can
// be put together from parts. It sits inside a group's pane and finds it by itself; `page` is
// the Settings page, with its stores and its question sheet. Like the pane, a part does nothing
// while it is out of sight: `showing` says when it is in sight and `shown()` is sent each time
// it comes into sight, which is when to ask the server for what the part shows. When `shown()`
// arrives `page` is there: read a store through it (`page.playback.load()`), not through a
// property of your own that follows `page`, which may still be catching up at that moment.
Column {
    id: root
    property Item pane: null
    readonly property Item page: pane !== null ? pane.page : null
    readonly property bool showing: page !== null && pane.showing
    signal shown()
    width: parent ? parent.width : 0
    onShowingChanged: if (showing) shown()
    Component.onCompleted: {
        var above = parent
        while (above && above.settingsPane === undefined) {
            above = above.parent
        }
        pane = above ? above.settingsPane : null
    }
}
