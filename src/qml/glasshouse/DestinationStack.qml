import QtQuick
import QtQuick.Controls

// The page stack of one sidebar destination. It is made the first time the destination is
// opened and kept, so the page is as you left it when you come back.
//
// The pages it holds are handed this stack as their `stackView` and push, pop and replace on it.
// The transitions are the classic frame's, kept.
StackView {
    id: stack
    property string destination: ""
    // True for a destination whose first page sits on an empty base page. Such a page's own Back
    // button then has something to go back to: the base, which tells the frame to return to
    // where the person came from.
    property bool hasBase: false
    property bool seeded: false
    signal emptied()
    // For the pages: the frame they are in (for toasts and for moving between places), the
    // page this look uses for the library, which the first-run check hands over to, and the
    // pages this look uses for a title and for the review of downloads, which the pages it holds
    // open.
    property Item frame: null
    property var libraryPage: undefined
    property var detailsPage: Qt.resolvedUrl("details/DetailsPage.qml")
    property var reviewPage: Qt.resolvedUrl("downloads/ReviewPage.qml")
    // A page drawn on the window's own wash says so; the stack's background then stays away.
    readonly property bool seeThrough: currentItem !== null && currentItem.seeThrough === true
    // The control the frame took the keyboard from when this place went out of sight, and how
    // that control had got it (by Tab, by a click...), so that the frame can give it back the
    // same way when the place is in sight again. Empty when the frame took nothing, and empty by
    // itself once that control is deleted.
    property Item keyboardTakenFrom: null
    property int keyboardTakenHow: Qt.OtherFocusReason

    initialItem: hasBase ? baseComponent : null
    onCurrentItemChanged: {
        if (hasBase && seeded && currentItem && currentItem.objectName === "destinationBase") {
            emptied()
        }
    }

    Component {
        id: baseComponent
        Item { objectName: "destinationBase" }
    }

    pushEnter: Transition {
        NumberAnimation { property: "x"; from: stack.width * 0.03; to: 0; duration: 150; easing.type: Easing.OutCubic }
        NumberAnimation { property: "opacity"; from: 0.0; to: 1.0; duration: 130 }
    }
    pushExit: Transition {
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.97; duration: 90 }
    }
    popEnter: Transition {
        NumberAnimation { property: "opacity"; from: 0.97; to: 1.0; duration: 110 }
    }
    popExit: Transition {
        NumberAnimation { property: "x"; from: 0; to: stack.width * 0.02; duration: 120; easing.type: Easing.InCubic }
        NumberAnimation { property: "opacity"; from: 1.0; to: 0.0; duration: 120 }
    }

    // The window's own ground (main.qml), not the kit's darker `Tokens.base`: a page that is not
    // see-through sits on the same grey as before.
    background: Rectangle {
        color: "#151515"
        opacity: stack.seeThrough ? 0 : 1
        Behavior on opacity { NumberAnimation { duration: 130 } }
    }
}
