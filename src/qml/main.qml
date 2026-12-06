import QtQuick 6.5
import QtQuick.Controls 6.5

// The window. It starts the session and loads the app's frame, glasshouse/Frame.qml. When the
// frame cannot be built (a part of Qt it needs is missing from this install, say) the window
// says so in plain words and stays open.
ApplicationWindow {
    id: root
    objectName: "elixirApplication"
    width: 1280
    height: 720
    // Narrower than this and Settings no longer fits beside its list of groups.
    minimumWidth: 960
    visible: true
    // Under the see-through title bar the name would be drawn across the toolbar. With no frame
    // there is no toolbar, so the name shows again.
    title: unifiedTitleBar && !frameFailed ? "" : "Elixir"
    color: ground

    // The window's own ground, and the colours and font of the words it shows when the frame
    // cannot be built. They are kept here, apart from the frame's kit, because those words are
    // shown exactly when the kit or the frame failed.
    readonly property color ground: "#151515"
    readonly property color wordsColor: "#F2F4F7"
    readonly property color quietWordsColor: "#B4BAC3"
    readonly property string wordsFont: "Open Sans"

    // The look an earlier version kept (KeptLook.qml). It is written back as the new look only
    // once the frame that tells the person has been built, and never when the frame cannot be.
    // The app's own settings are used, as no location is given.
    KeptLook {
        id: keptLook
        onReady: {
            root.keptLookRead = true
            root.startWhenReady()
        }
    }
    // The start waits for two things, whichever comes last: the kept look read, and this window
    // complete with everything in it. Only then can the frame be built before the session is
    // started, so that the frame is there to hear how the session starts.
    property bool keptLookRead: false
    property bool windowComplete: false
    property bool started: false
    Component.onCompleted: {
        windowComplete = true
        startWhenReady()
    }
    function startWhenReady() {
        if (started || !keptLookRead || !windowComplete) {
            return
        }
        started = true
        start()
    }
    // True when this start found the classic look kept: the frame tells the person it has been
    // retired.
    property bool lookRetired: false
    // False until the kept value has been read. The frame is built after that, so it can be
    // told; the kept value is written back only once the frame is built.
    property bool lookRead: false
    // How many frames have been built since the app started: one.
    property int framesBuilt: 0
    // True when the frame could not be built, and the window shows why instead.
    readonly property bool frameFailed: frameLoader.status === Loader.Error
    // What Qt said about the frame that could not be built.
    property string frameError: ""

    // On a Mac with a recent Qt, the frame runs under the title bar, as the design has it.
    // Older Qt versions do not know these two flags; the window then keeps its usual title bar.
    readonly property bool unifiedTitleBar: Qt.platform.os === "osx"
                                            && Qt.ExpandedClientAreaHint !== undefined
                                            && Qt.NoTitleBarBackgroundHint !== undefined
    flags: unifiedTitleBar ? (Qt.Window | Qt.ExpandedClientAreaHint | Qt.NoTitleBarBackgroundHint) : Qt.Window
    // Qt keeps a window's content clear of the title bar. This is how far down that puts it;
    // the frame is laid over that strip as well and told how tall it is.
    readonly property real titleBarInset: unifiedTitleBar ? contentItem.y : 0

    // The frame, and the names that tests, tours and the frame's own pages rely on.
    readonly property Item frame: frameLoader.item
    readonly property var navigationStack: frame ? frame.navigationStack : null
    readonly property var stackView: navigationStack
    readonly property var sidebar: frame ? frame.sidebarItem : null
    function goHome() { if (frame) frame.goHome() }
    function showLibrarySection(section) { if (frame) frame.showLibrarySection(section) }
    function openLive() { if (frame) frame.openLive() }
    function openAcquisition() { if (frame) frame.openAcquisition() }
    function openInitialHome() { if (frame) frame.openInitialHome() }

    // Run once, by startWhenReady(). Nothing is written here, so a frame that cannot be built
    // leaves the kept value as it was, and the person is told at the next start whose frame is
    // built.
    function start() {
        if (keptLook.foundClassic) {
            lookRetired = true
        }
        // The frame first, so that it is there to hear how the session starts.
        lookRead = true
        if (apiClient.hasRefreshToken) {
            apiClient.restoreSession()
        } else if (apiClient.authToken !== "") {
            apiClient.fetchMediaAcquisition()
            apiClient.fetchAcquisitionReleases("review_required", "", 50)
        }
    }

    Loader {
        id: frameLoader
        objectName: "frameLoader"
        y: -root.titleBarInset
        width: parent.width
        height: parent.height + root.titleBarInset
        // The frame is the window's whole content, so key focus goes to it, as it went to
        // the frame's parts when they stood directly in the window.
        focus: true
        active: root.lookRead
        source: "glasshouse/Frame.qml"
        onLoaded: {
            root.framesBuilt += 1
            console.log("Frame loaded: new look")
            if (item.titleBarInset !== undefined) {
                item.titleBarInset = Qt.binding(function() { return root.titleBarInset })
            }
            if (root.lookRetired) {
                // The sentence first, then the kept value written back as the new look, so
                // the next start says nothing. Written and stored in the file at once, not
                // left for the settings to store a moment later.
                if (item.lookRetired !== undefined) {
                    item.lookRetired = true
                }
                keptLook.frameBuilt(item)
            }
        }
        // The frame could not be built (a part of Qt it needs is missing from this install,
        // say). The window shows why in plain words, with what Qt said under them, and stays
        // open. Nothing is written, so a person who still had the classic look kept is told
        // at the next start whose frame is built.
        onStatusChanged: {
            if (status !== Loader.Error) {
                return
            }
            // A Loader keeps no text of its error; asking Qt for the same file again gives
            // the errors it printed.
            var detail = ""
            var component = Qt.createComponent(source)
            if (component && component.status === Component.Error) {
                detail = component.errorString().trim()
            }
            if (detail === "") {
                detail = "The frame " + source + " could not be made."
            }
            root.frameError = detail
            console.error("The app's frame could not be loaded:", detail)
        }
    }

    // The plain words shown when the frame cannot be built. They stand in the window's own
    // content, which Qt keeps clear of the title bar.
    Item {
        objectName: "frameFault"
        anchors.fill: parent
        visible: root.frameFailed

        Column {
            anchors.centerIn: parent
            width: Math.min(parent.width - 64, 560)
            spacing: 12

            Text {
                objectName: "frameFaultWords"
                width: parent.width
                text: "Elixir can't open its window. Install Elixir again."
                textFormat: Text.PlainText
                wrapMode: Text.WordWrap
                horizontalAlignment: Text.AlignHCenter
                color: root.wordsColor
                font.family: root.wordsFont
                font.pixelSize: 20
                font.weight: Font.DemiBold
            }

            TextEdit {
                objectName: "frameFaultDetail"
                width: parent.width
                text: root.frameError
                textFormat: TextEdit.PlainText
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WordWrap
                horizontalAlignment: TextEdit.AlignHCenter
                color: root.quietWordsColor
                font.family: root.wordsFont
                font.pixelSize: 12
            }
        }
    }

    // With no frame there is no strip to move the window by, so the window has its own over
    // the title bar's height while the words show. Off the Mac it has no height.
    Item {
        objectName: "frameFaultDrag"
        y: -root.titleBarInset
        width: parent.width
        height: root.titleBarInset
        visible: root.frameFailed
        DragHandler { target: null; onActiveChanged: if (active) root.startSystemMove() }
    }
}
