import QtQuick 6.5
import QtQuick.Controls 6.5
import QtCore

import Elixir 1.0

// The window. It starts the session, remembers which look is chosen and loads that look's
// frame: ClassicFrame.qml (the look the app has always had) or glasshouse/Frame.qml (the new
// one). Only one frame exists at a time. Switching looks builds the other frame from nothing.
ApplicationWindow {
    id: root
    objectName: "elixirApplication"
    width: 1280
    height: 720
    visible: true
    // Under the new look's see-through title bar the name would be drawn across the toolbar.
    title: unifiedTitleBar ? "" : "Elixir"
    color: Theme.appBg

    // The chosen look, remembered between runs. On is the new look, and the start with nothing stored.
    Settings {
        id: appearance
        category: "appearance"
        property bool glasshouse: true
    }
    readonly property bool glasshouseLook: appearance.glasshouse
    function setGlasshouseLook(on) {
        if (appearance.glasshouse === on) {
            return
        }
        announceLook = true
        // What the frame that is about to go knows and the next one should: which downloads
        // the person has already seen, so the badge does not count them all again.
        carriedSeen = frame && frame.seenAcquisitionIds ? frame.seenAcquisitionIds : null
        // Each look shows the library search in a box of its own, and the classic box cannot be
        // told what is being searched for. The search ends with the frame that showed it.
        libraryModel.searchQuery = ""
        // Later, not now: the request comes from inside the frame that is about to go.
        Qt.callLater(function() { appearance.glasshouse = on })
    }
    // True once the person has switched looks in this run, so the new frame can say so.
    property bool announceLook: false
    property var carriedSeen: null
    // False until the stored choice of look has been read. A frame loaded before that would be
    // the classic one whatever was stored, built only to be thrown away.
    property bool lookKnown: false
    // How many frames have been built since the app started: one, plus one for every switch.
    property int framesBuilt: 0

    // On a Mac with a recent Qt, the new look runs under the title bar, as the design has it.
    // Older Qt versions do not know these two flags; the window then keeps its usual title bar.
    readonly property bool unifiedTitleBar: glasshouseLook && Qt.platform.os === "osx"
                                            && Qt.ExpandedClientAreaHint !== undefined
                                            && Qt.NoTitleBarBackgroundHint !== undefined
    flags: unifiedTitleBar ? (Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint) : Qt.Window
    // Qt keeps a window's content clear of the title bar. This is how far down that puts it;
    // the new frame is laid over that strip as well and told how tall it is.
    readonly property real titleBarInset: unifiedTitleBar ? contentItem.y : 0

    // The frame in use, and the names that tests, tours and the frames' own pages rely on.
    readonly property Item frame: frameLoader.item
    readonly property var navigationStack: frame ? frame.navigationStack : null
    readonly property var stackView: navigationStack
    readonly property var sidebar: frame ? frame.sidebarItem : null
    function goHome() { if (frame) frame.goHome() }
    function showLibrarySection(section) { if (frame) frame.showLibrarySection(section) }
    function openLive() { if (frame) frame.openLive() }
    function openAcquisition() { if (frame) frame.openAcquisition() }
    function openInitialHome() { if (frame) frame.openInitialHome() }

    Component.onCompleted: {
        // The frame first, so that it is there to hear how the session starts.
        lookKnown = true
        if (apiClient.hasRefreshToken) {
            apiClient.restoreSession()
        } else if (apiClient.authToken !== "") {
            apiClient.fetchMediaAcquisition()
            apiClient.fetchAcquisitionReleases("review_required", "", 50)
        }
    }

    Loader {
        id: frameLoader
        y: -root.titleBarInset
        width: parent.width
        height: parent.height + root.titleBarInset
        // The frame is the window's whole content, so key focus goes to it, as it went to
        // the frame's parts when they stood directly in the window.
        focus: true
        active: root.lookKnown
        source: root.glasshouseLook ? "glasshouse/Frame.qml" : "ClassicFrame.qml"
        onLoaded: {
            root.framesBuilt += 1
            console.log("Frame loaded:", root.glasshouseLook ? "new look" : "classic look")
            if (item.titleBarInset !== undefined) {
                item.titleBarInset = Qt.binding(function() { return root.titleBarInset })
            }
            if (root.carriedSeen) {
                item.seenAcquisitionIds = root.carriedSeen
                root.carriedSeen = null
                item.refreshAcquisitionUnread()
            }
            if (item.announceLook !== undefined) {
                item.announceLook = root.announceLook
            }
        }
        // The new look could not be built (a part of Qt it needs is missing from this
        // install, say). Its own way back is inside it, so go back for the person and do not
        // leave them an empty window at every start. A classic frame that cannot be built ends
        // the app with an error, as a broken main.qml always has.
        onStatusChanged: {
            if (status !== Loader.Error) {
                return
            }
            if (root.glasshouseLook) {
                console.warn("The new look could not be loaded. Going back to the classic look.")
                appearance.glasshouse = false
            } else {
                console.error("The app's frame could not be loaded.")
                Qt.exit(-1)
            }
        }
    }

    Connections {
        target: root.frame
        ignoreUnknownSignals: true
        function onLookRequested(glasshouse) { root.setGlasshouseLook(glasshouse) }
    }
}
