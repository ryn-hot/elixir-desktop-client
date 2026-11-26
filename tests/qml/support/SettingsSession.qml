import QtQuick

// A stand-in for sessionManager in the tests of the rebuilt Settings screen: what the app keeps
// on this computer. Declare it with the id sessionManager. Its sign-out of the online account
// does what the app's does: the online account's sign-in goes with it (it reaches the stand-in
// declared with the id controlPlaneClient in the same test).
QtObject {
    property string baseUrl: "http://192.168.1.20:44301"
    property string networkType: "auto"
    property string registryUrl: "https://control.example.test"
    property string controlPlaneEmail: ""
    property string playbackQualityMode: "original"
    property string playbackMaxResolution: "unlimited"
    property int playbackMaxBitrateBps: 0
    readonly property var builtInContainers: ["mkv", "mp4", "webm"]
    readonly property var builtInVideoCodecs: ["h264", "hevc", "av1"]
    readonly property var builtInAudioCodecs: ["aac", "ac3", "opus"]
    property var playbackSupportedContainers: builtInContainers
    property var playbackSupportedVideoCodecs: builtInVideoCodecs
    property var playbackSupportedAudioCodecs: builtInAudioCodecs
    property int onlineCleared: 0
    property int authCleared: 0
    property int restored: 0
    function clearControlPlaneAuth() { onlineCleared += 1; controlPlaneClient.authToken = "" }
    // As the app does: this computer forgets the sign-in to the server (it reaches the stand-in
    // declared with the id apiClient in the same test). Nothing is sent.
    function clearAuth() { authCleared += 1; apiClient.authToken = "" }
    function same(a, b) { return JSON.stringify(a) === JSON.stringify(b) }
    function playbackFormatsAreBuiltIn() {
        return same(playbackSupportedContainers, builtInContainers) && same(playbackSupportedVideoCodecs, builtInVideoCodecs)
               && same(playbackSupportedAudioCodecs, builtInAudioCodecs)
    }
    function restoreBuiltInPlaybackFormats() {
        restored += 1
        playbackSupportedContainers = builtInContainers
        playbackSupportedVideoCodecs = builtInVideoCodecs
        playbackSupportedAudioCodecs = builtInAudioCodecs
    }
    // Back to how a test starts.
    function reset() {
        baseUrl = "http://192.168.1.20:44301"
        networkType = "auto"
        registryUrl = "https://control.example.test"
        controlPlaneEmail = ""
        playbackQualityMode = "original"
        playbackMaxResolution = "unlimited"
        playbackMaxBitrateBps = 0
        playbackSupportedContainers = builtInContainers
        playbackSupportedVideoCodecs = builtInVideoCodecs
        playbackSupportedAudioCodecs = builtInAudioCodecs
        onlineCleared = 0
        authCleared = 0
        restored = 0
    }
}
