import QtQuick
import QtQuick.Controls
import QtQuick.Window
import QtTest
import QtCore as Core
import Elixir.Testing 1.0
import "support" as Support

// The shipped first window (main.qml, from the app's resources) and the settings it reads.
//
// The window starts once its part for the kept look has read and the window itself is complete.
// It builds its frame first and only then, when a sign-in is kept, asks the client to bring it
// back: the client tells its first change at once, and the frame must be there to hear it.
// The window reads the app's objects by their context names, as in the app; here they are this
// test's own properties of the same names. The client, the session, the server finder and the
// online account are the Welcome page's stand-ins (the frame starts signed out, on that page),
// with what the frame reads besides. No QML warning of any kind is allowed.
//
// The part for the kept look uses a Settings that names no file, as in the app. The test program
// gives every test settings of its own, in a folder made for the run: the first test holds that,
// so that no window made here can read or write this computer's preferences.
TestCase {
    id: testCase
    name: "FirstWindow"
    when: windowShown

    // The app's objects, by the names main.cpp gives them.
    property var apiClient: null
    property var sessionManager: null
    property var serverDiscovery: null
    property var controlPlaneClient: null
    LibraryModel { id: libraryModel }
    QtObject { id: liveCatalogModel }
    QtObject {
        id: livePlayerController
        function routeExited() {}
    }
    QtObject {
        id: playerController
        function beginPlayback(info) {}
        function endSession() {}
    }

    // A window for the test program, so that the test starts when a window is shown.
    Window {
        id: testWindow
        width: 200; height: 100
        visible: true
    }

    // The Welcome page's client, with what the frame reads and calls besides. Nothing here answers
    // by itself.
    Component {
        id: clientMaker
        Support.WelcomeClient {
            signal requestFinished(double ticket, bool ok, var result)
            signal mediaAcquisitionChanged()
            signal acquisitionReviewChanged()
            signal playbackStarted(var info)
            signal playbackFailed(var error)
            signal profileSelected(string profileId)
            signal episodeNamesReceived(string seasonId, var episodes)
            signal networkProtectionChanged()
            signal marketplaceInstallationViewChanged()
            signal scanCompleted()
            property var mediaAcquisitionItems: []
            property var mediaAcquisitionStatus: ({})
            property var acquisitionReviewReleases: []
            property var networkProtectionStatus: ({})
            property bool marketplaceInstallationLoading: false
            property string marketplaceInstallationNotice: ""
            property var marketplaceInstallation: null
            property var marketplaceInstallationLastGood: null
            property var marketplaceInstallTargets: null
            property bool marketplaceInstallationHasOriginalStart: false
            property var marketplaceSearchResults: []
            property var extensionsInstalled: []
            property var extensionsStatusItems: []
            property double lastTicket: 0
            function beginRequestTicket() { lastTicket += 1; return lastTicket }
            function endRequestTicket(ticket) {}
            function fetchEpisodeNames(seasonId) {}
            function fetchNetworkProtectionStatus() {}
            function fetchMarketplaceInstallTargets(extensionId, after) {}
            function fetchMarketplaceDirectInstallTargets(after) {}
            function fetchCurrentMarketplaceInstallation() {}
            function pollMarketplaceInstallation() {}
            function installExtensionSource(url, path) {}
            function runScan(forceMetadata) {}
            function startPlayback(mediaId, fileId) {}
            function startEpisodePlayback(mediaId, episodeId) {}

            // The first change bringing a kept sign-in back tells, at that very moment: whether
            // the window being made has its frame.
            onRefreshInFlightChanged: if (refreshInFlight) testCase.renewalBegan()
        }
    }
    Component { id: sessionMaker; Support.WelcomeSession {} }
    Component { id: discoveryMaker; Support.WelcomeDiscovery {} }
    Component { id: onlineMaker; Support.WelcomeOnline {} }

    // Put in the first window as its footer, of no height, so that the test can find that window
    // while the window is still being made.
    Item { id: windowProbe; height: 0 }

    // What the client's first change found.
    property int renewalsBegun: 0
    property bool frameAtRenewal: false
    property string frameNameAtRenewal: ""
    property int framesBuiltAtRenewal: -1
    function renewalBegan() {
        renewalsBegun += 1
        var window = windowProbe.Window.window
        var frame = window ? window.frame : null
        frameAtRenewal = frame !== null && frame !== undefined
        frameNameAtRenewal = frameAtRenewal ? String(frame.objectName) : ""
        framesBuiltAtRenewal = window ? window.framesBuilt : -1
    }

    readonly property string home: "http://192.0.2.10:44301"
    property var client: null
    property var session: null
    property var discovery: null
    property var online: null

    function init() {
        failOnWarning(/./)                       // no warning of any kind
        renewalsBegun = 0
        frameAtRenewal = false
        frameNameAtRenewal = ""
        framesBuiltAtRenewal = -1
    }
    function cleanup() {
        client = null
        session = null
        discovery = null
        online = null
    }

    // The four stand-ins, as the app has them at start: signed out, a sign-in kept for this
    // server.
    function stand(options) {
        client = createTemporaryObject(clientMaker, testCase)
        session = createTemporaryObject(sessionMaker, testCase)
        discovery = createTemporaryObject(discoveryMaker, testCase)
        online = createTemporaryObject(onlineMaker, testCase)
        client.session = session
        online.session = session
        session.client = client
        session.online = online
        session.discovery = discovery
        session.setUp(options)
        apiClient = client
        sessionManager = session
        serverDiscovery = discovery
        controlPlaneClient = online
    }

    // The tests' own settings. A Settings that names no file, as the app's own parts name none,
    // keeps its values in the file the test program made for this run, not in this computer's
    // preferences.
    Component {
        id: unnamedSettings
        Core.Settings { category: "testsOwnSettings"; property string written: "" }
    }
    Component {
        id: namedSettings
        Core.Settings { category: "testsOwnSettings"; property string written: "" }
    }
    function test_a_settings_that_names_no_file_writes_in_the_tests_own_file() {
        var folder = String(testSettingsFolder)
        var file = String(testSettingsFile)
        verify(folder.indexOf("file:///") === 0 && folder.length > "file:///".length + 1, folder)
        verify(file.indexOf(folder) === 0, file + " is not in " + folder)
        verify(/\/QmlTests\.ini$/.test(file), file)
        verify(file.indexOf("/Library/Preferences/") < 0, file)
        verify(file.indexOf("ElixirMedia") < 0, file)

        var stamp = "written at " + Date.now()
        var unnamed = createTemporaryObject(unnamedSettings, testCase)
        verify(unnamed !== null)
        // Written and stored at once, as the part for the kept look writes.
        unnamed.written = stamp
        unnamed.setValue("written", stamp)
        unnamed.sync()
        // Read back from that very file, named.
        var named = createTemporaryObject(namedSettings, testCase, { location: testSettingsFile })
        verify(named !== null)
        compare(named.written, stamp)
    }

    // Signed out with a sign-in kept: the frame is built first, then the kept sign-in is brought
    // back, once, and the frame was there when the client told its first change.
    function test_the_frame_is_there_when_the_kept_sign_in_is_brought_back() {
        stand({ baseUrl: home, kept: [home] })
        verify(client.hasRefreshToken)
        compare(client.authToken, "")
        var component = Qt.createComponent("qrc:/qml/main.qml")
        compare(component.status, Component.Ready, component.errorString())
        var window = component.createObject(null, { footer: windowProbe })
        verify(window !== null)
        try {
            var restores = client.calls.filter(function(call) { return call.name === "restoreSession" })
            compare(restores.length, 1, "the session was started once")
            compare(renewalsBegun, 1)
            verify(frameAtRenewal, "the frame was not there when the session was started")
            compare(frameNameAtRenewal, "glasshouseFrame")
            compare(framesBuiltAtRenewal, 1)
            compare(window.framesBuilt, 1, "one frame was built")
            compare(window.frame.objectName, "glasshouseFrame")
            verify(!window.frameFailed)
            compare(window.frame.topName, "connectView")
        } finally {
            window.footer = null
            windowProbe.parent = null
            window.close()
            window.destroy()
        }
        tryVerify(function() { return windowProbe.Window.window === null })
    }

    // The window cannot be dragged narrower than its pages hold: below this Settings loses its
    // right-hand side.
    function test_the_window_has_a_smallest_width() {
        stand({ baseUrl: home, kept: [home] })
        var component = Qt.createComponent("qrc:/qml/main.qml")
        compare(component.status, Component.Ready, component.errorString())
        var window = component.createObject(null, { footer: windowProbe })
        verify(window !== null)
        try {
            compare(window.minimumWidth, 960)
            verify(window.width >= window.minimumWidth)
        } finally {
            window.footer = null
            windowProbe.parent = null
            window.close()
            window.destroy()
        }
        tryVerify(function() { return windowProbe.Window.window === null })
    }

    // The window keeps its own ground and its own colours for the words it shows when the frame
    // cannot be built, apart from the frame's kit. Both colours of words read on that ground: at
    // least 4.5 to 1, the contrast normal text needs.
    function contrast(a, b) {
        function linear(channel) {
            return channel <= 0.03928 ? channel / 12.92 : Math.pow((channel + 0.055) / 1.055, 2.4)
        }
        function luminance(color) {
            return 0.2126 * linear(color.r) + 0.7152 * linear(color.g) + 0.0722 * linear(color.b)
        }
        var high = Math.max(luminance(a), luminance(b))
        var low = Math.min(luminance(a), luminance(b))
        return (high + 0.05) / (low + 0.05)
    }
    function named(item, name) {
        if (item === null || item === undefined) {
            return null
        }
        if (item.objectName === name) {
            return item
        }
        var kids = item.children || []
        for (var i = 0; i < kids.length; ++i) {
            var found = named(kids[i], name)
            if (found !== null) {
                return found
            }
        }
        return null
    }
    function test_the_words_shown_without_a_frame_read_on_the_windows_own_ground() {
        stand({ baseUrl: home, kept: [home] })
        var component = Qt.createComponent("qrc:/qml/main.qml")
        compare(component.status, Component.Ready, component.errorString())
        var window = component.createObject(null, { footer: windowProbe })
        verify(window !== null)
        try {
            verify(Qt.colorEqual(window.ground, "#151515"))
            verify(Qt.colorEqual(window.color, window.ground))
            var words = named(window.contentItem, "frameFaultWords")
            var detail = named(window.contentItem, "frameFaultDetail")
            verify(words !== null && detail !== null)
            verify(Qt.colorEqual(words.color, window.wordsColor))
            verify(Qt.colorEqual(detail.color, window.quietWordsColor))
            compare(words.font.family, window.wordsFont)
            compare(detail.font.family, window.wordsFont)
            var main = contrast(window.wordsColor, window.ground)
            var quiet = contrast(window.quietWordsColor, window.ground)
            verify(main >= 4.5, "the words reach only " + main.toFixed(2) + " to 1")
            verify(quiet >= 4.5, "the detail reaches only " + quiet.toFixed(2) + " to 1")
        } finally {
            window.footer = null
            windowProbe.parent = null
            window.close()
            window.destroy()
        }
        tryVerify(function() { return windowProbe.Window.window === null })
    }
}
