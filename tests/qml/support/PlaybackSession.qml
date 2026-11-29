import QtQuick

// A stand-in for sessionManager in the tests of the rebuilt player: only the player's settings
// that this computer keeps.
//
// What it imitates of the real SessionManager (src/backend/SessionManager.h/.cpp):
//   - subtitleMode starts as "default" when nothing was ever stored (SessionManager.cpp:116);
//     subtitleLang and subtitleTitle start empty.
//   - playbackVolume (0 to 100, default 100) and playbackMuted (default false), as the C++
//     correction of this milestone adds them beside the subtitle choice.
//   - Each setter tells of a change only when the value differs (SessionManager.cpp:574-581),
//     as a QML property of a plain type does.
// What it does NOT imitate:
//   - Nothing is stored anywhere, and nothing is clamped: the real setter of the volume keeps
//     it within 0 to 100 itself (SessionManager.cpp, setPlaybackVolume).
//   - The real app rebuilds the client's capabilities from these values the moment one is
//     written (main.cpp:355-360). Here PlaybackClient reads them at the moment of each play
//     request instead, which comes to the same thing for what a request carries.
//
// Every write is noted in `writes`, in order, so a test can see what was written and when:
//     { name: "subtitleLang", value: "eng" }
QtObject {
    id: root
    property string subtitleMode: "default"
    property string subtitleLang: ""
    property string subtitleTitle: ""
    property int playbackVolume: 100
    property bool playbackMuted: false

    property var writes: []
    function noteWrite(name, value) { writes = writes.concat([{ name: name, value: value }]) }
    onSubtitleModeChanged: noteWrite("subtitleMode", subtitleMode)
    onSubtitleLangChanged: noteWrite("subtitleLang", subtitleLang)
    onSubtitleTitleChanged: noteWrite("subtitleTitle", subtitleTitle)
    onPlaybackVolumeChanged: noteWrite("playbackVolume", playbackVolume)
    onPlaybackMutedChanged: noteWrite("playbackMuted", playbackMuted)

    // The values written to one setting, in order.
    function written(name) {
        var out = []
        for (var i = 0; i < writes.length; ++i) {
            if (writes[i].name === name) {
                out.push(writes[i].value)
            }
        }
        return out
    }
    // What the client would send as the subtitle part of its capabilities now.
    function subtitleChoice() {
        return { subtitle_mode: subtitleMode, preferred_subtitle_language: subtitleLang, preferred_subtitle_title: subtitleTitle }
    }
}
