import QtQuick

// The player's logic. Not visual: it reads the context names playerController, apiClient and
// sessionManager as views/PlayerView.qml did, and takes the surface as `mpv`. It holds no words
// a person reads: it gives states and numbers, and PlayerText makes the words.
//
// views/PlayerView.qml was retired; its line numbers here are of client commit 9f9c81c.
//
// Carried over from views/PlayerView.qml function by function, under their own names and with
// their own bodies, changed only where said here. The two drop-downs are gone: every
// audioCombo.currentIndex and subtitleCombo.currentIndex of the logic is audioIndex and
// subtitleIndex, which become -1 when their list is emptied, as a ComboBox's do. The rows carry
// `words` (and an audio row `channels`) beside the classic player's roles; label stays the key a choice is
// matched by.
//
//   name                            lines in PlayerView.qml   what changed
//   stackView, controlsVisible,     12-14                     not here: the page's (PlayerPage.qml)
//   scrubbing
//   lastTrackCount … subtitleReload… 15-23                    as it was
//   automationActionsText …         24-33                     not here: PlayerAutomation.qml
//   automationFrameCaptureRequested
//   videoSelectionRepairRequested   34                        as it was
//   sessionMessage                  35-39                     not here: words, in PlayerText
//   audioTracks, subtitleTracks     41-42                     the rows gain words (and channels)
//   formatTime                      44-54                     as it was (PlayerText.clock shows it)
//   showControls                    56-59                     the controls are the page's: it
//                                                             sends controlsWanted
//   labelForTrack                   61-81                     as it was
//   normalizeKey                    83-88                     as it was
//   dumpTrackList                   90-128                    as it was
//   findSubtitleMatch               130-146                   as it was
//   applySubtitlePreference         148-197                   subtitleIndex for the combo
//   applySubtitleSid                199-223                   as it was
//   ensureEnglishDefaultForSession  225-232                   English only when no choice
//                                                             was ever made (mode "default" or "")
//   requestSubtitleReload           234-241                   nothing for a playback
//                                                             the server has ended
//   clearTracks                     243-246                   the chosen rows go to -1 with the lists;
//                                                             hasTrackChoice goes false with them
//   resetTrackState                 248-254                   as it was
//   (the scripted runner, 256-628)                            PlayerAutomation.qml; it hears
//                                                             positionRead where the 500 ms
//                                                             timer called it (1771-1772)
//   toFiniteNumber                  630-636                   as it was
//   readPlaybackPosition            638-650                   as it was
//   mapValue                        652-657                   as it was
//   (the words, 659-1054)                                     PlayerText.qml (joinParts and the rest)
//   loadCurrentStream               1056-1069                 for the start and the end: tells mpv
//                                                             keep-open, keep-open-pause "no" and
//                                                             where a film sent as it is starts
//                                                             (the logic's place, or "none" again);
//                                                             sets the volume and mute; the first
//                                                             tracks' wait is firstTracksMs or
//                                                             firstTracksHlsMs; then watchLoad: the
//                                                             next read is thrown away, and the load
//                                                             begins "starting", or is a seek's
//                                                             reload within the same playback
//   refreshTracks                   1071-1194                 audioIndex, subtitleIndex; an audio
//                                                             row keeps its channels; each row gets
//                                                             its words, made with its whole list;
//                                                             a list is rewritten only when
//                                                             its rows differ from those it holds,
//                                                             every role compared, while the
//                                                             chosen rows, the audio preference and
//                                                             applySubtitlePreference run as they did;
//                                                             hasTrackChoice is set once the rows
//                                                             are filled
//   applyHeaders                    1196-1198                 as it was
//   hideTimer                       1223-1231                 not here: the page's
//   Back                            1271-1277                 leave(stack): stopHere() and the pop.
//                                                             stopHere() is the classic page's first two calls
//                                                             (the runner's stop), after it marks
//                                                             leaving, ends any busy state, the
//                                                             place asked for and noAnswer
//   Play now, Cancel                1440, 1460-1463           playNextNow(): nothing once the server
//                                                             ended the playback; a reset inside it
//                                                             begins "next". cancelNext(): the same
//                                                             guard, and the end of the file is told
//                                                             at once (endIfOver); then showControls
//   Skip onClicked                  1488-1491                 skipActiveSegment(): nothing for a
//                                                             playback that is over; while a load's
//                                                             picture is awaited only kept as the
//                                                             place wanted, as a skip (O1), and
//                                                             nothing with no playback held (K-A);
//                                                             clears
//                                                             a refused seek's notice;
//                                                             the picture follows the clock; on a
//                                                             stream the server
//                                                             restarts it begins "seeking" as
//                                                             seekTo does, and while a seek is out
//                                                             it is kept as the place wanted and
//                                                             sent as a skip (S1); a place kept at
//                                                             the limit gives way to it; the
//                                                             logic's call is wrapped in hadSession
//                                                             and noteLogicReset (the next episode)
//   slider release                  1516-1527                 seekTo(seconds): the classic page's two branches,
//                                                             nothing for a playback that is over;
//                                                             while a load's picture is awaited
//                                                             only kept as the place wanted (O1),
//                                                             and nothing with no playback held
//                                                             (K-A); clears a refused seek's notice;
//                                                             on a stream the server
//                                                             restarts it
//                                                             marks the start reached and stops the
//                                                             resume timer, begins "seeking" (the
//                                                             page's pause, then the seek, then the
//                                                             logic's own newest target), or keeps
//                                                             the place wanted while a seek is out
//                                                             (S1); on a film the player seeks
//                                                             itself it ends the wait for the start,
//                                                             a place kept at the limit gives way,
//                                                             the picture follows the logic's own
//                                                             skip, and the place is held for
//                                                             the scrubber; then noteLogicReset
//   Play/Pause onClicked            1536-1540                 togglePause(); does nothing for a
//                                                             playback that is over, or while the
//                                                             page is busy with anything; the
//                                                             logic's call is wrapped in hadSession
//                                                             and noteLogicReset
//   Stop, the notice's Stop         1546-1550, 1736-1744      gone: Back does the same three calls
//   audio onActivated               1585-1594                 chooseAudio(index): a row outside the
//                                                             list is nothing; sets audioIndex
//   subtitle onActivated            1613-1629                 chooseSubtitle(index): the same, and
//                                                             subtitleIndex
//   Retry, Retry from, Lower        1686, 1703, 1721          tryAgain(), tryAgainFrom(),
//                                                             tryLowerQuality(): begin a busy state
//                                                             and clear a refused seek's notice;
//                                                             Lower only when offered
//   500 ms timer                    1763-1783                 positionTimer, readPlayback(), which
//                                                             is readSurface(true): a watch and the
//                                                             feed; also stops once the server ended
//                                                             the playback. The body,
//                                                             as the machine beside it says:
//                                                             - returns at once without a surface;
//                                                             - the first read after a load is
//                                                               thrown away (the runner still hears
//                                                               positionRead when it has a time);
//                                                             - the start reached is marked at the
//                                                               read, by the surface alone;
//                                                             - the time is fed through
//                                                               feedPosition,
//                                                               not between a seek's answer and its
//                                                               new picture moving, and not after
//                                                               K1 until the picture is back where
//                                                               K1 sent it;
//                                                             - the runner's two lines are
//                                                               positionRead();
//                                                             - the place asked for is let go once
//                                                               the clock is within 1.5 s of it;
//                                                             - eof-reached is read before pause,
//                                                               and mpv's pause is copied only
//                                                               when it is a yes or no and the
//                                                               file is not at its end;
//                                                             - an end read during the wait for
//                                                               the start is the end when the start
//                                                               is the film's end, else K1 plays the
//                                                               film from its beginning, once; four
//                                                               watches after K1 that still show
//                                                               the end are the end;
//                                                             - a load whose first usable read is
//                                                               the end has its picture,
//                                                               and after the limit a hung start
//                                                               with a place kept (K-C);
//                                                             - an end in an answered seek's reload
//                                                               ends "seeking" and undoes the page's
//                                                               own pause in the logic;
//                                                             - the end is told through endIfOver
//                                                               (not while the countdown can run or
//                                                               while "seeking"), not by a bare
//                                                               endSession;
//                                                             - the picture is watched (a load's
//                                                               picture there goes through
//                                                               pictureThere, O1); each call into
//                                                               the logic is followed by
//                                                               noteLogicReset
//   (new) watchTimer                                          T2: watchSurface(), readSurface(false),
//                                                             every watchMs (100 ms) while
//                                                             pictureAwaited: the per-watch half of
//                                                             the read above; nothing fed, no
//                                                             positionRead, no stall counted
//   4 s timer                       1785-1798                 sessionTimer, askServer(): as it was;
//                                                             stops once the server ended the
//                                                             playback
//   upNextCountdownTimer            1800-1808                 countdownTimer (renamed, as the core's
//                                                             timers are properties): not once the
//                                                             server ended the playback; a next
//                                                             episode its tick starts begins "next"
//   trackRefreshTimer               1810-1815                 its wait is set at the load; nothing
//                                                             without a surface or once the
//                                                             playback is no longer active, and it
//                                                             is stopped then
//   automationActionTimer           1817-1836                 PlayerAutomation.qml
//   6 s track timer                 1838-1843                 trackRereadTimer; as it was; nothing
//                                                             without a surface
//   subtitleVerifyTimer             1845-1864                 as it was; nothing without a surface
//   subtitleReloadTimer             1866-1880                 begins "subtitles" and clears a refused
//                                                             seek's notice; a late one starts
//                                                             nothing once the playback is over;
//                                                             marks the
//                                                             restart so that the choice is kept
//   Component.onCompleted           1882-1889                 startOnce(): also when the surface
//                                                             comes later, and only once
//   Component.onDestruction         1891-1893                 not here: the page's (its drop-in
//                                                             contract)
//   onAuthTokenChanged              1897-1899                 as it was, but nothing without a
//                                                             surface (startOnce gives the header
//                                                             when the surface comes)
//   onSessionPolled                 1900-1902                 as it was
//   onSessionIdChanged              1907-1916                 the page's own subtitle
//                                                             restart keeps userSelectedSubtitle;
//                                                             the runner's lines (1909-1914) are
//                                                             PlayerAutomation's; a place kept for
//                                                             the playback before is dropped (K-A);
//                                                             a new playback clears what the last
//                                                             one left
//                                                             (newPlayback, also "the page asked to
//                                                             stop"), and a reset is looked at a
//                                                             turn later for the next episode
//                                                             (afterReset)
//   onStreamUrlChanged              1917-1924                 nothing before the first load
//                                                             (startOnce makes it) or for a playback
//                                                             the server ended; the
//                                                             load waits one turn: streamUrl is set
//                                                             before seekOffset and
//                                                             serverSeekRequired
//   onActiveChanged                 1925-1930                 a finished film is not
//                                                             stopped; nothing without a surface;
//                                                             also stops the first tracks' read,
//                                                             the stall and the place asked for;
//                                                             holds or frees the limit
//   onPausedChanged                 1931-1938                 sends controlsWanted (the page holds
//                                                             the controls while paused); holds or
//                                                             frees the limit
//   onUpNextChanged                 1939-1943                 does nothing now: the card stays
//                                                             by itself, so the countdown no
//                                                             longer shows the controls
//   onSessionStateChanged           1944-1948                 nothing without a surface; at "ended"
//                                                             and "error" also ends a busy state
//                                                             (and drops a place wanted), the stall
//                                                             and the place asked for, stops the
//                                                             resume timer, and clears the limit's
//                                                             give-up; at "error" also the
//                                                             subtitle restart's mark and a refused
//                                                             seek's notice
//   (new) onSeekCompleted, onSeekFailed, onPlaybackSessionGone: the busy state "seeking", the
//   place wanted (S1; dropped when it is the place answered, or after a refusal when it lies
//   within half a second of the clock), the refused seek, a playback the server ended; one found
//   gone also clears the limit's give-up
//   (new) limitTimer: the limit; a place wanted is kept through it. tryAgainAfterNoAnswer:
//   tryAgain's or tryAgainFrom's calls, with that place kept for the new playback's picture;
//   nothing unless noAnswerRetry (a playback was held at the limit)
//   (new) nextOffered(map): the one check for "is a next episode offered", for upNext and for the
//   copy kept at the end; feedPosition, followLogicsPlace, playFromBeginning, backReached,
//   startIsTheEnd, finishFilm, watchPicture, readSurface, watchSurface, opening, pictureThere
//   (O1), startOnce, loadAfterUrlChange, startFor, waitingForStart, seekPictureAwaited,
//   beginSeeking, followLogicsTarget, seekOut, keepWanted, sendWanted, seekReload, skipTarget,
//   watchLoad, pictureTime, beginBusy, endBusy, personPaused, holdLimit, clearAskedTarget,
//   clearRefusedSeek, noteLogicReset, afterReset, upNextOffered, newPlayback, withWords,
//   rowsWithWords, sameRows, plainCopy, sameSeconds; setVolume, setMuted, toggleMute,
//   playNextAfterEnd: see each
//
// How some cases are settled:
//   - A pause by the person while a playback opens: a finite time read then is the picture being
//     there (it ends "starting", "subtitles", "again", "lower" and "next"), and the limit does not
//     count while the person has paused. The page's own pause for a seek is not the person's.
//   - The end of an episode while the next episode's countdown runs is not told: the countdown
//     goes on and the logic starts the next episode, as it always has. Cancel, or a countdown that
//     cannot run, tells the end at once.
//   - Moving the volume while muted unmutes.
//   - shownTarget: the place a seek asked for, while the clock has not caught up with it.
//   - A seek the client refuses inside playerController.seek ends "seeking" there and then.
//   - Play/Pause is not offered while busy. A pause while a playback opens can still come
//     from outside the page (mpv's own, the scripted runner), and is handled as above.
// While a seek is out (the machine of the reads is written beside readPlayback):
//   - While "seeking", busyTarget and shownTarget are the newest place wanted (S1). The page asks
//     for a seek, a step and a skip with the same seekTo and skipActiveSegment as ever, and a step
//     counts from shownTarget; the core decides whether it goes now or waits.
//   - The reload of an older seek's answer while the place wanted is out keeps the picture paused.
// While a load's picture is awaited:
//   - O1: while a load's picture is awaited, seekTo and skipActiveSegment only keep the place
//     wanted (the page's calls and its shownTarget stay as they were). A seek does not move
//     the start waited for; resumeStart 0 holds "once per load", and watchLoad (not the
//     answer) empties lastPictureTime.
//   - T2: the watch every 100 ms while a picture is awaited (watchTimer, watchMs).
//   - K1's seek and the resume timer's are calls into the logic too: the picture goes where
//     the logic is.
// The life of a kept place (K-A to K-D, in the machine beside
// readPlayback): wantedCarried, noAnswerTarget, nearClock, dropWantedOfOtherPlayback (at
// onSessionIdChanged) and reviveHungSeek (at onSeekCompleted and onSeekFailed); T-A in
// watchLoad.
// Also: noAnswerRetry and noAnswerHeld (Try again only beside a playback held); the
// carry kept through a limit before the retry's playback (limitTimer, watchLoad); the road of
// a hung start after the limit whose first usable read is the end (readSurface); finishFilm
// clears "No answer".
//
// The intervals of the timers are properties, so that a test can hold them and move them by
// hand (each timer is a property too: positionTimer, watchTimer, sessionTimer, countdownTimer,
// trackRefreshTimer, trackRereadTimer, subtitleVerifyTimer, subtitleReloadTimer, limitTimer,
// resumeTimer, seekNoticeTimer, shownTargetTimer).
Item {
    id: root
    visible: false

    // ---- what the page gives ----
    property var mpv: null
    property var playerText: null          // gives trackWords(row, channels, rows) for the rows' words

    // ---- carried (PlayerView.qml 15-23, 34) ----
    property int lastTrackCount: -1
    property int lastAudioTrackCount: 0
    property int lastSubtitleTrackCount: 0
    property string lastTrackDumpSignature: ""
    property string preferredAudioLabel: ""
    property bool userSelectedAudio: false
    property int pendingSubtitleSid: -1
    property int subtitleSwitchAttempts: 0
    property bool userSelectedSubtitle: false
    property bool replacementFileLoaded: false
    property bool timelinePreviewsAvailable: false
    property int subtitleControlsMargin: 0
    property int savedPlainSubtitleMargin: -1
    property int appliedPlainSubtitleMargin: -1
    onTimelinePreviewsAvailableChanged: updatePlainSubtitleMargin()
    onSubtitleControlsMarginChanged: updatePlainSubtitleMargin()
    property bool subtitleReloadPending: false
    property bool videoSelectionRepairRequested: false

    // ---- the lists that replace the two drop-downs ----
    readonly property ListModel audioTracks: ListModel {}
    readonly property ListModel subtitleTracks: ListModel {}
    property int audioIndex: -1
    property int subtitleIndex: -1
    // Set once the rows are filled again (and cleared with them), not bound to the counts: a
    // reread empties both lists before it fills them, and must not say "no choice" meanwhile.
    readonly property bool hasTrackChoice: trackChoiceNow

    // ---- what the page is doing ----
    // One of "", "starting", "seeking", "subtitles", "again", "lower", "next".
    property string busy: ""
    // Where a seek is going, while "seeking": the newest place wanted (S1), else the target
    // whose answer the page waits for.
    property double busyTarget: -1
    // S1: a place the person wanted while a seek was out, sent when that seek is answered; -1
    // for none.
    property double wantedTarget: -1
    // Where the scrubber shows a seek going (-1 for none): busyTarget while "seeking" or while a
    // place wanted is kept (O1, and after the limit); after a seek on a film the player
    // seeks itself, the place asked for until the clock is within 1.5 s of it or shownTargetMs
    // has passed, so that the scrubber does not jump back for a read.
    readonly property double shownTarget: bitmapSeekPreparing ? bitmapSeekTarget
        : busy === "seeking" || wantedTarget >= 0 ? busyTarget : askedTarget
    readonly property bool bitmapSeekPreparing: bitmapSeekTarget >= 0
    property bool bitmapSeekWaiting: false
    property bool bitmapTrackReady: false
    property double bitmapSeekTarget: -1
    property double bitmapSeekRequestedTarget: -1
    property int bitmapSeekRevision: 0
    property double bitmapCommitTarget: -1
    property bool bitmapCommitPaused: false
    property int bitmapCommitRevision: 0
    property bool stalled: false            // the picture stood still for two reads while it should play
    property bool noAnswer: false           // a busy state ran into the limit
    property string noAnswerOf: ""          // which one
    // "Try again" is offered at "No answer" only when a playback was held at the limit: with
    // none, the start that hung is still out, and a second one would stand beside it. It is set
    // at the limit and kept until the next busy state, so it does not change while the panel goes.
    readonly property bool noAnswerRetry: noAnswerHeld
    property bool finished: false           // the film ran out
    property var nextAtEnd: ({})            // a plain copy of upNext made at the end, before it is emptied
    property var preferencesAtEnd: ({})     // and of playbackPreferences, which the next words read
    // The place the person asked for with a seek the server refused (the logic's own target for
    // its own seek); -1 for none.
    property double refusedSeekTarget: -1
    property bool leaving: false            // the page asked to stop
    readonly property bool serverDone: playerController.sessionState === "ended"
                                       || playerController.sessionState === "error"
    // What the page shows when nothing plays and nothing starts.
    readonly property string ended: busy !== "" ? ""
        : noAnswer ? "noAnswer"
        : playerController.sessionState === "error" ? "failed"
        : playerController.sessionState === "ended" ? "stopped"
        : finished ? "finished"
        : ""
    // The volume kept on this computer, 0 to 100, and mute.
    readonly property int volume: sessionManager.playbackVolume !== undefined ? sessionManager.playbackVolume : 100
    readonly property bool muted: sessionManager.playbackMuted === true

    // The page shows the controls when the logic asks (the classic page's showControls).
    signal controlsWanted()
    // A time was read from the surface (where the 500 ms timer ran the runner's observation
    // and its start rule, PlayerView.qml 1771-1772).
    signal positionRead()

    // ---- the intervals ----
    property int readMs: 500
    property int watchMs: 100               // the watch of the surface while a picture is awaited (T2)
    property int askMs: 4000
    property int countdownMs: 1000
    property int firstTracksMs: 500
    property int firstTracksHlsMs: 1200
    property int rereadMs: 6000
    property int verifyMs: 450
    property int reloadMs: 250
    property int limitMs: 60000
    property int resumeWaitMs: 5000
    property int seekNoticeMs: 6000
    property int shownTargetMs: 2000

    // ---- inside ----
    property bool completed: false
    property bool started: false
    property bool startOptionSet: false     // mpv was told where to start; it keeps that for the next file
    property double resumeStart: 0          // where mpv was told to start the file loaded last
    property bool resumeReached: true
    property int resumeTries: 0
    property var lastPictureTime: null
    property int stillReads: 0
    property bool pictureMoved: false
    property string loadedSession: ""
    property bool seekAnswered: false
    property bool subtitleRestarting: false
    property bool resetHadNext: false
    property double askedTarget: -1         // the place a seek the player makes itself asked for
    property bool atEnd: false              // mpv said, at the last read, that the file reached its end
    property bool trackChoiceNow: false     // what hasTrackChoice says
    property bool seekReloaded: false       // the answered seek's new address was given to the surface
    property bool beyondEnd: false          // the file had no place at its start; mpv is leaving its end
    property double seekTarget: -1          // the target of the seek out whose answer counts
    property double personTarget: -1        // the place the person asked for with that seek
    property bool wantedSkip: false         // the place wanted came from Skip
    property bool wantedCarried: false      // "Try again" carries the place to the playback it starts
    property double noAnswerTarget: -1      // the target of a seek that ran into the limit
    property bool noAnswerHeld: false       // a playback was held when the limit came
    property bool freshLoad: false          // the next read is the first after a load: thrown away
    property bool backAwaited: false        // after K1: nothing fed until the picture is back
    property double backTarget: 0           // where K1 sent the picture (0, or the logic's own skip)
    property double k1EndTime: -1           // mpv's time at the end K1 read, or -1
    property int endWatches: 0              // watches in a row after K1 that still show the end
    // A picture is awaited (T2): a load's first read, a load's picture, the start, K1's way back,
    // or the picture of an answered seek. The surface is then watched every watchMs.
    readonly property bool pictureAwaited: freshLoad
        || busy === "starting" || busy === "again" || busy === "lower" || busy === "next" || busy === "subtitles"
        || (busy === "seeking" && seekAnswered)
        || (!resumeReached && resumeStart > 0 && !playerController.serverSeekRequired)
        || backAwaited || beyondEnd

    function formatTime(seconds) {
        var s = Math.floor(seconds || 0)
        var m = Math.floor(s / 60)
        var h = Math.floor(m / 60)
        s = s % 60
        m = m % 60
        if (h > 0) {
            return h + ":" + (m < 10 ? "0" + m : m) + ":" + (s < 10 ? "0" + s : s)
        }
        return m + ":" + (s < 10 ? "0" + s : s)
    }

    function showControls() {
        controlsWanted()
    }

    function labelForTrack(track) {
        var labelParts = []
        var lang = track.lang
        if (!lang && track.metadata && track.metadata.language) {
            lang = track.metadata.language
        }
        if (lang) {
            labelParts.push(String(lang).toUpperCase())
        }
        var title = track.title
        if (!title && track.metadata) {
            title = track.metadata.comment || track.metadata.title || ""
        }
        if (title) {
            labelParts.push(title)
        }
        if (labelParts.length === 0) {
            labelParts.push("Track " + track.id)
        }
        return labelParts.join(" • ")
    }

    function normalizeKey(value) {
        if (value === undefined || value === null) {
            return ""
        }
        return String(value).trim().toLowerCase()
    }

    function dumpTrackList(reason, trackList) {
        var tracks = trackList || mpv.getProperty("track-list")
        if (!tracks || tracks.length === undefined) {
            console.log("TRACK_DUMP", reason, "track-list unavailable")
            return
        }
        var signatureParts = []
        var lines = []
        for (var i = 0; i < tracks.length; i++) {
            var t = tracks[i]
            if (!t) {
                continue
            }
            var lang = t.lang || (t.metadata ? t.metadata.language : "")
            var title = t.title || (t.metadata ? (t.metadata.comment || t.metadata.title) : "")
            var sig = [t.type, t.id, lang, title, t.default, t.selected].join("|")
            signatureParts.push(sig)
            lines.push(
                "[" + i + "]" +
                " type=" + t.type +
                " id=" + t.id +
                " lang=" + (lang || "-") +
                " title=" + (title || "-") +
                " default=" + (t.default === true) +
                " selected=" + (t.selected === true)
            )
        }
        var signature = signatureParts.join(";")
        if (signature === lastTrackDumpSignature) {
            return
        }
        lastTrackDumpSignature = signature
        var sid = mpv.getProperty("sid")
        var subVis = mpv.getProperty("sub-visibility")
        console.log("TRACK_DUMP", reason, "tracks=" + tracks.length, "sid=" + sid, "subVis=" + subVis)
        for (var j = 0; j < lines.length; j++) {
            console.log("TRACK_DUMP", lines[j])
        }
    }

    function findSubtitleMatch(langKey, titleKey) {
        var matchIndex = -1
        for (var i = 1; i < subtitleTracks.count; i++) {
            var entry = subtitleTracks.get(i)
            var entryLang = normalizeKey(entry.lang)
            var entryTitle = normalizeKey(entry.title || entry.label)
            if (langKey && entryLang !== langKey) {
                continue
            }
            if (titleKey && entryTitle !== titleKey) {
                continue
            }
            matchIndex = i
            break
        }
        return matchIndex
    }

    function exactSubtitleSid() {
        const id = String(playerController.exactSubtitleId || "")
        if (id === "off") return "no"
        const external = String(playerController.subtitleUrl || "")
        const tracks = mpv.getProperty("track-list") || []
        for (const track of tracks) {
            if (track.type !== "sub") continue
            if (external && track.external && track["external-filename"] === external) return Number(track.id)
            if (!external && playerController.serverSeekRequired
                    && playerController.exactSubtitleAction === "convert_text_to_webvtt") return Number(track.id)
            if (!external && !track.external && !playerController.serverSeekRequired
                    && id === "embedded:" + track["ff-index"]) return Number(track.id)
        }
        return null
    }

    // mpv scales text margins to 720 pixels. Keep native positions for styled and bitmap
    // tracks, and restore the viewer's own margin once the controls are gone.
    function restorePlainSubtitleMargin() {
        if (savedPlainSubtitleMargin < 0) return
        if (mpv && appliedPlainSubtitleMargin !== savedPlainSubtitleMargin)
            mpv.setPropertyAsync("sub-margin-y", savedPlainSubtitleMargin)
        savedPlainSubtitleMargin = -1
        appliedPlainSubtitleMargin = -1
    }

    function updatePlainSubtitleMargin(trackId) {
        const exact = String(playerController.exactSubtitleId || "")
        if (!mpv || typeof mpv.getProperty !== "function" || subtitleControlsMargin <= 0
                || (!timelinePreviewsAvailable && (exact === "" || exact === "off"))) {
            restorePlainSubtitleMargin()
            return
        }
        const sid = trackId === undefined ? String(mpv.getProperty("sid")) : String(trackId)
        const selected = (mpv.getProperty("track-list") || []).find(track => track.type === "sub"
            && (String(track.id) === sid || sid === "auto" && track.selected === true))
        const codec = String(selected && selected.codec || "").toLowerCase()
        if (!["subrip", "srt", "webvtt", "mov_text", "tx3g"].includes(codec)
                || (!timelinePreviewsAvailable && exactSubtitleSid() !== Number(selected.id))) {
            restorePlainSubtitleMargin()
            return
        }
        if (savedPlainSubtitleMargin < 0) {
            const margin = mpv.getProperty("sub-margin-y")
            if (margin === null || margin === undefined || !Number.isFinite(Number(margin))) return
            savedPlainSubtitleMargin = Number(margin)
            appliedPlainSubtitleMargin = savedPlainSubtitleMargin
        }
        const target = Math.max(savedPlainSubtitleMargin, subtitleControlsMargin)
        if (target !== appliedPlainSubtitleMargin) {
            mpv.setPropertyAsync("sub-margin-y", target)
            appliedPlainSubtitleMargin = target
        }
    }

    function exactNativeAudioId() {
        const index = playerController.replacementAudioStream
        if (!Number.isInteger(index) || index < 0 || playerController.mode !== "direct_play" || userSelectedAudio)
            return null
        const track = (mpv.getProperty("track-list") || []).find(track =>
            track.type === "audio" && track["ff-index"] === index)
        return track ? track.id : null
    }

    function replacementSubtitleReady() {
        if (!replacementFileLoaded) return false
        const audio = exactNativeAudioId()
        if (audio !== null && String(mpv.getProperty("aid")) !== String(audio)) return false
        const action = playerController.exactSubtitleAction
        if (action === "burn_in") return true
        const expected = exactSubtitleSid()
        if (expected === null) return false
        const current = mpv.getProperty("sid")
        return (expected === "no" && current === false || String(current) === String(expected))
            && (expected === "no" || mpv.getProperty("sub-visibility") === true)
    }

    function applySubtitlePreference(selectedIndex) {
        if ((playerController.exactSubtitleId || playerController.subtitleUrl) && !userSelectedSubtitle) {
            const expected = exactSubtitleSid()
            if (expected !== null) {
                root.subtitleIndex = expected === "no" ? 0 : selectedIndex
                applySubtitleSid(expected, "exact-track")
            }
            return
        }
        var mode = sessionManager.subtitleMode || "default"
        if (mode === "off") {
            root.subtitleIndex = 0
            applySubtitleSid("no", "mode=off")
            console.log("SUB_APPLY", "mode=off")
            return
        }

        if (mode === "track") {
            var langKey = normalizeKey(sessionManager.subtitleLang)
            var titleKey = normalizeKey(sessionManager.subtitleTitle)
            var matchIndex = findSubtitleMatch(langKey, titleKey)
            if (matchIndex > 0) {
                root.subtitleIndex = matchIndex
                applySubtitleSid(Number(subtitleTracks.get(matchIndex).trackId), "mode=track")
                console.log("SUB_APPLY", "mode=track", "index=" + matchIndex, "label=" + subtitleTracks.get(matchIndex).label)
                return
            }
        }

        var preferredIndex = -1
        var englishIndex = -1
        for (var i = 1; i < subtitleTracks.count; i++) {
            var entry = subtitleTracks.get(i)
            if (entry.isDefault && preferredIndex === -1) {
                preferredIndex = i
            }
            if (normalizeKey(entry.lang) === "eng" && englishIndex === -1) {
                englishIndex = i
            }
        }
        if (preferredIndex < 1 && englishIndex > 0) {
            preferredIndex = englishIndex
        }
        if (preferredIndex < 1 && subtitleTracks.count > 1) {
            preferredIndex = 1
        }
        if (preferredIndex < 1) {
            preferredIndex = Math.min(selectedIndex, subtitleTracks.count - 1)
        }

        root.subtitleIndex = preferredIndex
        if (preferredIndex > 0) {
            applySubtitleSid(Number(subtitleTracks.get(preferredIndex).trackId), "mode=default")
            console.log("SUB_APPLY", "mode=default", "index=" + preferredIndex, "label=" + subtitleTracks.get(preferredIndex).label)
        } else {
            console.log("SUB_APPLY", "mode=default", "no-subtitles")
        }
    }

    function applySubtitleSid(targetSid, reason) {
        var target = targetSid
        var current = mpv.getProperty("sid")
        updatePlainSubtitleMargin(target)
        if (target === "no") {
            mpv.setPropertyAsync("sid", "no")
            mpv.setPropertyAsync("sub-visibility", false)
            pendingSubtitleSid = -1
            subtitleSwitchAttempts = 0
            console.log("SUB_SWITCH", reason, "sid=no current=" + current)
            return
        }
        if (String(current) === String(target)) {
            mpv.setPropertyAsync("sub-visibility", true)
            pendingSubtitleSid = -1
            subtitleSwitchAttempts = 0
            console.log("SUB_SWITCH", reason, "sid=" + target, "already-selected")
            return
        }
        pendingSubtitleSid = Number(target)
        subtitleSwitchAttempts = 0
        mpv.setPropertyAsync("sid", pendingSubtitleSid)
        mpv.setPropertyAsync("sub-visibility", true)
        console.log("SUB_SWITCH", reason, "sid=" + pendingSubtitleSid, "current=" + current)
        subtitleVerifyTimer.restart()
    }

    // The classic player wrote English over any choice at every change of playback, and
    // the change a subtitle restart makes comes before the new request is built, so a
    // non-English choice was asked for in English. English is now the default only when no
    // choice was ever made.
    function ensureEnglishDefaultForSession() {
        var mode = sessionManager.subtitleMode
        if (mode !== undefined && mode !== null && mode !== "" && mode !== "default") {
            return
        }
        sessionManager.subtitleMode = "track"
        sessionManager.subtitleLang = "eng"
        sessionManager.subtitleTitle = ""
        console.log("SUB_DEFAULT", "english")
    }

    function requestSubtitleReload(reason) {
        if (!playerController.active || !playerController.serverSeekRequired) {
            return
        }
        // A restart would send a new request for a playback the server ended.
        if (serverDone) {
            return
        }
        subtitleReloadPending = true
        subtitleReloadTimer.restart()
        console.log("SUB_RELOAD", reason)
    }

    function clearTracks() {
        audioTracks.clear()
        subtitleTracks.clear()
        // As the two drop-downs did when their lists were emptied.
        root.audioIndex = -1
        root.subtitleIndex = -1
        trackChoiceNow = false
    }

    function resetTrackState() {
        restorePlainSubtitleMargin()
        lastTrackCount = -1
        lastAudioTrackCount = 0
        lastSubtitleTrackCount = 0
        videoSelectionRepairRequested = false
        clearTracks()
    }

    function toFiniteNumber(value) {
        var num = Number(value)
        if (isNaN(num) || !isFinite(num)) {
            return null
        }
        return num
    }

    function readPlaybackPosition() {
        var pos = toFiniteNumber(mpv.getProperty("time-pos"))
        if (pos === null) {
            pos = toFiniteNumber(mpv.getProperty("playback-time"))
        }
        if (pos === null) {
            var percent = toFiniteNumber(mpv.getProperty("percent-pos"))
            if (percent !== null && playerController.duration > 0) {
                pos = (percent / 100.0) * playerController.duration
            }
        }
        return pos
    }

    function mapValue(map, key) {
        if (!map || map[key] === undefined || map[key] === null) {
            return ""
        }
        return String(map[key])
    }

    function loadCurrentStream(reason) {
        if (playerController.streamUrl === "") {
            return
        }
        applyHeaders()
        resetTrackState()
        replacementFileLoaded = false
        mpv.setPropertyAsync("vid", "auto")
        // The end of a film: the last picture stays there, and mpv can say it reached it. mpv
        // would also pause there, and stay paused after a seek back; that pause is nobody's.
        mpv.setPropertyAsync("keep-open", "yes")
        mpv.setPropertyAsync("keep-open-pause", "no")
        // A film the player seeks itself starts at the logic's place (startFor). mpv
        // keeps "start" for every later file, so it is put back when the next one needs none.
        var start = startFor()
        if (start > 0) {
            mpv.setPropertyAsync("start", String(start))
            startOptionSet = true
        } else if (startOptionSet) {
            mpv.setPropertyAsync("start", "none")
            startOptionSet = false
        }
        mpv.setPropertyAsync("volume", volume)
        mpv.setPropertyAsync("mute", muted)
        const load = ["loadfile", playerController.streamUrl, "replace"]
        const delivery = playerController.delivery
        if (playerController.exactSubtitleId && playerController.exactSubtitleAction === "convert_text_to_webvtt"
                && (delivery === "hls_mpegts" || delivery === "hls_adaptive_mpegts")) {
            // Older libavformat can skip an active WebVTT cue while probing the TS frame rate.
            load.push("-1", "demuxer-lavf-o-add=fpsprobesize=0")
        }
        mpv.commandAsync(load)
        mpv.setPropertyAsync("pause", (playerController.subtitleReplacementPending === true
                                      || playerController.subtitleRestoreStart >= 0)
                                      && playerController.paused)
        trackRefreshTimer.interval = mpv.hlsDelivery ? firstTracksHlsMs : firstTracksMs
        trackRefreshTimer.restart()
        showControls()
        dumpTrackList(reason)
        watchLoad(start)
    }

    function refreshTracks() {
        var trackList = mpv.getProperty("track-list")
        if (!trackList || trackList.length === undefined) {
            return
        }
        if (trackList.length !== lastTrackCount) {
            console.log("track-list updated", trackList.length)
            lastTrackCount = trackList.length
        }
        dumpTrackList("refresh-start", trackList)

        var nextAudio = []
        var nextSubtitles = []
        var audioIndex = 0
        var subtitleIndex = 0
        var videoTrackCount = 0
        var selectedVideo = false
        var firstVideoTrackId = -1

        for (var i = 0; i < trackList.length; i++) {
            var track = trackList[i]
            if (!track || !track.type) {
                continue
            }
            if (track.type === "video") {
                videoTrackCount += 1
                if (firstVideoTrackId < 0) {
                    firstVideoTrackId = Number(track.id)
                }
                selectedVideo = selectedVideo || track.selected === true
                continue
            }
            if (track.type === "audio") {
                var audioLang = track.lang
                if (!audioLang && track.metadata && track.metadata.language) {
                    audioLang = track.metadata.language
                }
                var audioTitle = track.title
                if (!audioTitle && track.metadata) {
                    audioTitle = track.metadata.comment || track.metadata.title || ""
                }
                nextAudio.push({
                    label: labelForTrack(track),
                    trackId: String(track.id),
                    lang: audioLang || "",
                    title: audioTitle || "",
                    channels: Number(track["demux-channel-count"]) || 0
                })
                if (track.selected && audioIndex === 0) {
                    audioIndex = nextAudio.length
                }
            }
            if (track.type === "sub") {
                var subLang = track.lang
                if (!subLang && track.metadata && track.metadata.language) {
                    subLang = track.metadata.language
                }
                var subTitle = track.title
                if (!subTitle && track.metadata) {
                    subTitle = track.metadata.comment || track.metadata.title || ""
                }
                nextSubtitles.push({
                    label: labelForTrack(track),
                    trackId: String(track.id),
                    lang: subLang || "",
                    title: subTitle || "",
                    isDefault: track.default === true
                })
                if (track.selected && subtitleIndex === 0) {
                    subtitleIndex = nextSubtitles.length
                }
            }
        }

        if (videoTrackCount > 0 && !selectedVideo && !videoSelectionRepairRequested) {
            videoSelectionRepairRequested = true
            console.log("VIDEO_SELECT", "repair vid=" + firstVideoTrackId)
            mpv.selectVideoTrack(firstVideoTrackId)
        }

        if (playerController.serverSeekRequired) {
            if (nextSubtitles.length === 0 && lastSubtitleTrackCount > 0) {
                dumpTrackList("refresh-skip-empty", trackList)
                return
            }
            if (nextSubtitles.length < lastSubtitleTrackCount) {
                dumpTrackList("refresh-skip-shrink", trackList)
                return
            }
            if (nextAudio.length < lastAudioTrackCount) {
                dumpTrackList("refresh-skip-audio", trackList)
                return
            }
        }

        // The rows as the classic page made them; a list is rewritten only when they differ from the rows it holds, so
        // that a reread finding the same tracks touches no row (a menu open on them keeps its
        // scroll place, and a press held across the reread).
        var audioRows = rowsWithWords([{ label: "Auto", trackId: "auto" }].concat(nextAudio))
        var subtitleRows = rowsWithWords([{ label: "Off", trackId: "no" }].concat(nextSubtitles))
        if (!sameRows(audioTracks, audioRows)) {
            audioTracks.clear()
            for (var ai = 0; ai < audioRows.length; ai++) {
                audioTracks.append(audioRows[ai])
            }
        }
        if (!sameRows(subtitleTracks, subtitleRows)) {
            subtitleTracks.clear()
            for (var si = 0; si < subtitleRows.length; si++) {
                subtitleTracks.append(subtitleRows[si])
            }
        }

        root.audioIndex = Math.min(audioIndex, audioTracks.count - 1)
        root.subtitleIndex = Math.min(subtitleIndex, subtitleTracks.count - 1)
        trackChoiceNow = subtitleTracks.count > 1 || audioTracks.count > 2

        const exactAudio = exactNativeAudioId()
        if (exactAudio !== null) {
            for (let i = 1; i < audioTracks.count; ++i) {
                if (audioTracks.get(i).trackId === String(exactAudio)) {
                    root.audioIndex = i
                    break
                }
            }
            if (String(mpv.getProperty("aid")) !== String(exactAudio)) mpv.setPropertyAsync("aid", exactAudio)
        } else if (preferredAudioLabel !== "") {
            for (var prefAudioIndex = 1; prefAudioIndex < audioTracks.count; prefAudioIndex++) {
                if (audioTracks.get(prefAudioIndex).label === preferredAudioLabel) {
                    root.audioIndex = prefAudioIndex
                    mpv.setPropertyAsync("aid", Number(audioTracks.get(prefAudioIndex).trackId))
                    break
                }
            }
        }
        updatePlainSubtitleMargin()
        applySubtitlePreference(subtitleIndex)

        lastAudioTrackCount = nextAudio.length
        lastSubtitleTrackCount = nextSubtitles.length
        dumpTrackList("refresh-applied", trackList)
    }

    function applyHeaders() {
        mpv.setAuthorizationHeader(apiClient.authToken)
    }

    // ---- what the controls call ----
    // The audio drop-down's onActivated (PlayerView.qml 1585-1594).
    function chooseAudio(index) {
        if (index < 0 || index >= audioTracks.count) {
            return
        }
        userSelectedAudio = true
        root.audioIndex = index
        var entry = audioTracks.get(index)
        if (entry.trackId === "auto") {
            preferredAudioLabel = ""
            mpv.setPropertyAsync("aid", "auto")
        } else {
            preferredAudioLabel = entry.label
            mpv.setPropertyAsync("aid", Number(entry.trackId))
        }
    }

    // The subtitle drop-down's onActivated (PlayerView.qml 1613-1629).
    function chooseSubtitle(index) {
        if (index < 0 || index >= subtitleTracks.count) {
            return
        }
        root.subtitleIndex = index
        var entry = subtitleTracks.get(index)
        if (entry.trackId === "no") {
            sessionManager.subtitleMode = "off"
            sessionManager.subtitleLang = ""
            sessionManager.subtitleTitle = ""
            applySubtitleSid("no", "user=off")
            userSelectedSubtitle = true
        } else {
            sessionManager.subtitleMode = "track"
            sessionManager.subtitleLang = entry.lang || ""
            sessionManager.subtitleTitle = entry.title || entry.label || ""
            applySubtitleSid(Number(entry.trackId), "user=track")
            userSelectedSubtitle = true
            requestSubtitleReload("user-switch")
        }
    }

    // The slider's release (PlayerView.qml 1516-1527). A seek on a stream the server restarts
    // makes the page busy until the server has answered and the picture moves again.
    function seekTo(seconds, bitmapPrepared) {
        if (finished || serverDone) {
            return
        }
        var value = seconds
        // O1: while the page waits for a load's picture the place is only kept, as S1 keeps it
        // while a seek is out, and it goes once the picture is there (pictureThere). K-A: with
        // no playback held there is nothing to count from, so nothing is kept.
        if (opening()) {
            if (playerController.sessionId === "") {
                return
            }
            clearRefusedSeek()
            keepWanted(value, false)
            return
        }
        if (!playerController.active || playerController.sessionId === "") {
            return
        }
        // A new request of the person's; the last refusal is not told beside it.
        clearRefusedSeek()
        var hadSession = true
        if (playerController.serverSeekRequired) {
            // S1: one seek out at a time. A newer place waits, shown, for the answer.
            if (seekOut()) {
                keepWanted(value, false)
                return
            }
            const bitmapSeek = value > 0 && playerController.bitmapSeekPreparation === true
                && typeof apiClient.preparePlaybackBitmapSeek === "function"
                && typeof playerController.seekPreparedBitmap === "function"
            const usePrepared = bitmapSeek && (bitmapPrepared === true || bitmapTrackReady)
            if (bitmapSeek && !usePrepared) {
                bitmapSeekTarget = value
                bitmapSeekRevision = playerController.seekRevision()
                requestBitmapSeekPreparation()
                return
            }
            cancelBitmapSeek()
            resumeReached = true
            resumeTimer.stop()
            bitmapCommitTarget = usePrepared ? value : -1
            bitmapCommitPaused = playerController.paused
            beginSeeking(value)
            // A refusal can arrive inside this call; onSeekFailed then ends "seeking" at once,
            // which is why the target is set first.
            if (usePrepared) {
                playerController.seekPreparedBitmap(value)
                bitmapCommitRevision = playerController.seekRevision()
            } else {
                playerController.seek(value)
            }
            followLogicsTarget()
        } else {
            resumeReached = true
            resumeTimer.stop()
            // A place kept at the limit gives way to this one.
            wantedTarget = -1
            wantedSkip = false
            mpv.setPropertyAsync("time-pos", value)
            playerController.seek(value)
            // A place inside a part skipped by itself moves the logic on; the picture follows.
            followLogicsPlace(value)
            // mpv reaches the place a moment later; until then a read would put the clock back.
            askedTarget = playerController.position
            shownTargetTimer.restart()
        }
        noteLogicReset(hadSession)
    }

    function cancelBitmapSeek() {
        bitmapSeekTarget = -1
        bitmapSeekWaiting = false
        bitmapSeekRetry.stop()
    }

    function requestBitmapSeekPreparation() {
        if (!bitmapSeekPreparing || bitmapSeekRequestedTarget >= 0) return
        if (!playerController.active || finished || serverDone || opening()
                || bitmapSeekRevision !== playerController.seekRevision()) {
            cancelBitmapSeek()
            return
        }
        bitmapSeekRequestedTarget = bitmapSeekTarget
        apiClient.preparePlaybackBitmapSeek(playerController.sessionId, bitmapSeekRequestedTarget)
    }

    function bitmapSeekPreparationAnswered(data) {
        const requested = bitmapSeekRequestedTarget
        bitmapSeekRequestedTarget = -1
        if (!bitmapSeekPreparing || requested < 0) return
        if (!playerController.active || finished || serverDone || opening()
                || bitmapSeekRevision !== playerController.seekRevision()) {
            cancelBitmapSeek()
            return
        }
        if (!sameSeconds(requested, bitmapSeekTarget)) {
            requestBitmapSeekPreparation()
            return
        }
        if (data && data.status === "preparing_bitmap") {
            bitmapSeekWaiting = true
            bitmapSeekRetry.interval = Math.max(500, Math.min(5000, Number(data.retry_after_ms) || 1000))
            bitmapSeekRetry.restart()
            return
        }
        const target = bitmapSeekTarget
        cancelBitmapSeek()
        if (data && data.ready === true) {
            bitmapTrackReady = true
            seekTo(target, true)
        } else {
            refusedSeekTarget = target
            seekNoticeTimer.restart()
        }
    }

    // The Play/Pause button (PlayerView.qml 1536-1540). Not offered while the page is busy with
    // anything: the picture is not there yet, or the page paused it itself.
    function togglePause() {
        if (finished || serverDone || busy !== "") {
            return
        }
        var next = !playerController.paused
        mpv.setPropertyAsync("pause", next)
        var hadSession = playerController.sessionId !== ""
        playerController.setPaused(next)
        noteLogicReset(hadSession)
    }

    // The Skip button (PlayerView.qml 1488-1491). On a stream the player seeks
    // itself the logic moves only its clock, so the picture is moved to it here. On a stream the
    // server restarts the skip is a seek like any other: the page pauses and waits, as seekTo.
    function skipActiveSegment() {
        if (finished || serverDone) {
            return
        }
        var target = skipTarget()
        // O1: while the page waits for a load's picture the skip is kept, as a seek is; with no
        // playback held, nothing (K-A).
        if (opening()) {
            if (playerController.sessionId === "") {
                return
            }
            if (target >= 0) {
                clearRefusedSeek()
                keepWanted(target, true)
            }
            showControls()
            return
        }
        // A new request of the person's.
        if (target >= 0) {
            clearRefusedSeek()
        }
        var server = target >= 0 && playerController.serverSeekRequired
        // S1: while a seek is out the skip is kept as the place wanted, and sent as a skip.
        if (server && seekOut()) {
            keepWanted(target, true)
            showControls()
            return
        }
        if (server) {
            beginSeeking(target)
        }
        var before = playerController.position
        var hadSession = playerController.sessionId !== ""
        playerController.skipActiveSegment()
        noteLogicReset(hadSession)
        followLogicsTarget()
        // Whenever the logic moved its clock, however little: a skip pressed a second before the
        // segment's end must still move the picture, or the next time read pulls the clock back.
        if (!playerController.serverSeekRequired && playerController.active
                && Math.abs(playerController.position - before) > 0.05) {
            mpv.setPropertyAsync("time-pos", playerController.position)
            // A place kept at the limit gives way to this one.
            wantedTarget = -1
            wantedSkip = false
        }
        showControls()
    }

    // The next-episode card's buttons (PlayerView.qml 1440, 1460-1463).
    function playNextNow() {
        if (serverDone) {
            return
        }
        var hadSession = playerController.sessionId !== ""
        playerController.playUpNextNow()
        noteLogicReset(hadSession)
    }
    function cancelNext() {
        if (serverDone) {
            return
        }
        playerController.cancelUpNextAutoplay()
        // At the end of the file the countdown was all that held the end back.
        endIfOver(mpv ? mpv.getProperty("eof-reached") === true : false)
        showControls()
    }
    // "Play now" on the card shown at the end of a film: the logic forgot the next episode when
    // the playback ended, so it is asked for from the copy kept at the end.
    function playNextAfterEnd() {
        if (!finished || !nextOffered(nextAtEnd)) {
            return
        }
        var next = nextAtEnd || ({})
        var mediaItemId = String(next.media_item_id || next.mediaItemId || next.series_id || next.seriesId || "").trim()
        var episodeId = String(next.episode_id || next.episodeId || "").trim()
        if (mediaItemId === "" || episodeId === "") {
            return
        }
        beginBusy("next")
        apiClient.startEpisodePlayback(mediaItemId, episodeId)
    }

    // The failure panel's choices (PlayerView.qml 1686, 1703, 1721).
    // A refused seek's notice is not told again once a retry begins.
    function tryAgain() {
        clearRefusedSeek()
        beginBusy("again")
        playerController.retrySamePlan()
    }
    function tryAgainFrom() {
        clearRefusedSeek()
        beginBusy("again")
        playerController.retryFromCurrentPosition()
    }
    function tryLowerQuality() {
        if (!playerController.lowerQualityRetryAvailable) {
            return
        }
        clearRefusedSeek()
        beginBusy("lower")
        playerController.retryWithLowerQuality()
    }
    // "Try again" after the limit: a start that hung is asked for again as it was; a seek or
    // anything later, from where the clock is. A place wanted when the limit came is kept
    // and goes once the new playback's picture is there (O1).
    function tryAgainAfterNoAnswer() {
        if (!noAnswer || !noAnswerRetry) {
            return
        }
        var kind = noAnswerOf
        var place = wantedTarget
        var asSkip = wantedSkip
        noAnswer = false
        noAnswerOf = ""
        clearRefusedSeek()
        beginBusy("again")
        if (place >= 0) {
            keepWanted(place, asSkip)
            // K-A: the one place that crosses to another playback, the one this retry starts.
            wantedCarried = true
        }
        if (kind === "starting") {
            playerController.retrySamePlan()
        } else {
            playerController.retryFromCurrentPosition()
        }
    }

    // Back (PlayerView.qml 1271-1277): the classic page's three calls, whatever the page is busy with.
    function leave(stack) {
        stopHere()
        if (stack) {
            stack.pop()
        }
    }
    // Back's first two calls without the pop (the scripted runner's stop). The page asked to
    // stop, so the logic's reset is not taken for the next episode.
    function stopHere() {
        leaving = true
        // Nothing the page was busy with is waited for after this, not even by the limit.
        endBusy()
        clearAskedTarget()
        noAnswer = false
        playerController.endSession()
        mpv.commandAsync(["stop"])
    }

    function setVolume(value) {
        var level = Math.round(Number(value))
        if (isNaN(level)) {
            return
        }
        level = Math.max(0, Math.min(100, level))
        sessionManager.playbackVolume = level
        mpv.setPropertyAsync("volume", level)
        // Moving the volume while muted means the person wants to hear it.
        if (muted) {
            setMuted(false)
        }
    }
    function setMuted(on) {
        sessionManager.playbackMuted = on === true
        mpv.setPropertyAsync("mute", on === true)
    }
    function toggleMute() {
        setMuted(!muted)
    }

    function clearRefusedSeek() {
        refusedSeekTarget = -1
        seekNoticeTimer.stop()
    }

    // ---- the timers' bodies ----
    // The machine of the reads:
    //  1. A load is a stream address given to mpv (loadCurrentStream). The first read after any
    //     load is thrown away: nothing fed, no end told, no picture counted, as mpv may still
    //     answer for the file it is about to leave.
    //  2. O1: while the page waits for the picture of a load (busy "starting", "again", "lower",
    //     "next" or "subtitles"), a seek or a Skip of the person's asks nothing of the surface,
    //     the logic or the server. The place is kept as the place wanted (wantedTarget and
    //     wantedSkip; busyTarget and shownTarget show it), as S1 keeps it while a seek is out.
    //     When that wait ends with the picture there (it moves, the person paused it, or the
    //     first usable read is already the end), the place goes by the ordinary road: on a
    //     film the player seeks itself the seek as if pressed then; on a stream the server
    //     restarts the server's seek, "seeking". When the wait ends any other way (a failure,
    //     the server's end, Back) the place is dropped; at the limit it is kept, and "Try again"
    //     goes on to it once the new playback's picture is there.
    //     The life of a kept place, as one rule:
    //     K-A. It belongs to the playback it was pressed for. While the logic holds no playback
    //          (sessionId "", between the logic's reset and the next answer), a seek or a Skip
    //          is not kept and does nothing: there is nothing to count from. When the sessionId
    //          changes, a place kept for the playback before is dropped, but for the one place
    //          "Try again" carries after the limit, which goes to the playback it starts only.
    //          That carry outlives a second limit reached before the retry's playback is held
    //          (limitTimer): the late answer's playback is "starting" with the place kept
    //          (watchLoad), and the place goes once its picture is there.
    //     K-B. While a place is kept, the logic is fed nothing on a stream the server restarts,
    //          whatever the page is busy with, so its own skip never goes out ahead of the place
    //          (feedPosition).
    //     K-C. After the limit it lives only while "No answer came from the server." shows, and
    //          for the carried place, on into its late answer's "starting". If the hung start's
    //          picture comes by itself, it goes by the ordinary road (watchPicture,
    //          pictureThere), also when the first usable read is the end (as above: the film
    //          is not told finished); if the hung seek's late answer comes, that is the seek's
    //          answer (reviveHungSeek) and it goes as S1 says. With busy "" and no such panel,
    //          nothing is ever kept.
    //     "Try again" is offered at the limit only when a playback is held (noAnswerRetry). With
    //     none (sessionId "": the retry's, the next episode's, the lower quality's or the
    //     subtitle restart's own start not answered), that start is still out and a second one
    //     would stand beside it: the page offers Back alone, and tryAgainAfterNoAnswer does
    //     nothing. A late answer then plays as any other. A film told finished clears "No
    //     answer" (finishFilm): an end read after the limit with nothing kept is the end.
    //     K-D. At the moment it would be sent, a place within half a second of the logic's
    //          clock is dropped: nothing is asked (pictureThere, the answers' handlers).
    //  3. A film the player seeks itself is loaded at the logic's place (startFor). The wait for
    //     that start is the surface's alone: nothing is fed until mpv's time reaches the start
    //     the load was given; the resume timer tells mpv that start again, then takes the
    //     picture's own place for the truth. Then mpv's time less seekOffset is fed.
    //  4. An end read during that wait is the end when the start lies within two seconds of the
    //     film's length; else the file lacks the place (K1): the film plays from its beginning.
    //     K1 sets resumeStart to 0, which ends the wait, and that is what makes it act once per
    //     load. The page is still busy then: nothing is fed, and the picture is not counted as
    //     there, until a read shows it back where K1 sent it. Four watches in a row after K1
    //     that still show the end are the end.
    //  5. After each call the core makes into the logic on a film the player seeks itself
    //     (a seek, K1's seek, the resume timer's seek, a fed time, a skip), the picture is sent
    //     to the logic's place when that lies more than 0.05 s from where the picture was sent:
    //     the logic skipped a part by itself.
    //  6. A change of address within the same playback is a seek's reload, never "starting".
    //  7. On a stream the server restarts one seek is out at a time (S1): a newer place wanted is
    //     kept and shown, and sent at the answer, whether that worked or was refused; but it is
    //     dropped when it is the place just answered, and after a refusal when it lies
    //     within half a second of the clock put back, with no notice.
    //  8. A fed time is the logic's own new seek only when the logic's target changed in it.
    //  9. After an answer and its reload nothing is fed until the new picture moves; that ends
    //     "seeking". An end found there ends "seeking" too, undoes the page's own pause in the
    //     logic, and is told, or held for the countdown, as any end. The old stream's end while
    //     a seek is out is not the film's.
    // 10. A refusal ends "seeking" and tells the place the person asked for (not when a reload to
    //     that very place follows); the notice goes when a new request of the person's begins,
    //     the playback fails, or a retry begins.
    // 11. The limit starts once per request and per busy state, never at a read. "ended",
    //     "error" and a playback found gone clear its give-up.
    // T2, what is per watch and what is per read. While pictureAwaited the surface is watched
    // every watchMs (100 ms) by watchTimer; the 500 ms timer reads it as ever. A read is a watch
    // and more. Per watch (either timer): the thrown-away first read after a load (the first
    // watch, whichever timer makes it), the start reached, K1 and the way back from it, the end,
    // and the picture moving with what that ends. Per read only (the 500 ms timer): the logic
    // fed, positionRead, the place asked for let go, mpv's pause copied into the logic, and the
    // stall counted. So the disc goes within about two watches of the picture moving, and the
    // logic and the runner hear the surface at most every 500 ms, as the classic page did. T-A: a load starts
    // both counts afresh (watchLoad), so the thrown-away first watch comes a watch period after
    // the load, and no deciding read or watch comes sooner than a watch period after that.
    // The 500 ms timer (PlayerView.qml 1767-1782).
    function readPlayback() {
        readSurface(true)
    }
    // The watch timer (T2): a watch alone.
    function watchSurface() {
        readSurface(false)
    }
    function readSurface(fed) {
        if (!mpv) {
            return
        }
        var pos = readPlaybackPosition()
        if (freshLoad) {
            freshLoad = false
            if (fed && pos !== null) {
                positionRead()
            }
            return
        }
        if (backAwaited && pos !== null && backReached(pos)) {
            backAwaited = false
        }
        // The start the load was given is reached: from here mpv's time is the film's place.
        if (pos !== null && waitingForStart() && pos >= resumeStart - 1.0) {
            resumeReached = true
            resumeTimer.stop()
        }
        if (fed && pos !== null) {
            if (!backAwaited && !seekPictureAwaited()) {
                var hadSession = playerController.sessionId !== ""
                feedPosition(pos)
                noteLogicReset(hadSession)
            }
            positionRead()
            if (askedTarget >= 0 && Math.abs(playerController.position - askedTarget) <= 1.5) {
                clearAskedTarget()
            }
        }
        var eofReached = mpv.getProperty("eof-reached")
        if (fed) {
            var paused = mpv.getProperty("pause")
            // The pause mpv makes at the end is not the person's. A value that is
            // not a yes or no is no pause.
            if (typeof paused === "boolean" && eofReached !== true) {
                var hadSessionPaused = playerController.sessionId !== ""
                playerController.setPaused(paused)
                noteLogicReset(hadSessionPaused)
            }
        }
        // After K1 the end is hidden until mpv has left it: no end, or its time moved. A file
        // shorter than a watch can be at its end again at every watch: four in a row are the end.
        if (beyondEnd) {
            if (eofReached !== true || (pos !== null && !(k1EndTime >= 0 && Math.abs(pos - k1EndTime) <= 0.01))) {
                beyondEnd = false
            } else {
                endWatches += 1
                if (endWatches >= 4) {
                    beyondEnd = false
                    backAwaited = false
                }
            }
        }
        if (eofReached === true && waitingForStart() && playerController.active) {
            if (!startIsTheEnd()) {
                playFromBeginning()
            } else {
                resumeReached = true
                resumeTimer.stop()
            }
        }
        if (beyondEnd) {
            eofReached = false
        }
        // A load whose first usable read is already the end has its picture, the last one.
        // A place wanted that goes now moves the picture from the end, which is then not told.
        // After the limit a hung start with a place kept is read the same way (K-C).
        var hungStart = busy === "" && noAnswer && noAnswerOf !== "seeking" && wantedTarget >= 0
        if (eofReached === true && (opening() || hungStart) && playerController.active && !waitingForStart() && !backAwaited
                && loadedSession !== "" && loadedSession === playerController.sessionId) {
            if (hungStart) {
                noAnswer = false
            }
            if (pictureThere()) {
                eofReached = false
            }
        }
        if (eofReached === true && busy === "seeking" && seekAnswered && seekReloaded && playerController.active) {
            endBusy()
            var hadSessionEnd = playerController.sessionId !== ""
            playerController.setPaused(false)
            noteLogicReset(hadSessionEnd)
        }
        atEnd = eofReached === true && playerController.active
        endIfOver(eofReached === true)
        watchPicture(fed)
    }

    // The end of the file is told unless the next episode's countdown can still run: then the
    // countdown goes on and the logic starts the next episode when it runs out, as it always has.
    function endIfOver(eofReached) {
        if (eofReached !== true || !playerController.active) {
            return
        }
        if (busy === "seeking") {
            return
        }
        if (beyondEnd || waitingForStart()) {
            return
        }
        if (playerController.upNextPromptVisible && playerController.upNextCountdownRemaining >= 0) {
            return
        }
        finishFilm()
    }

    // The 4 s timer (PlayerView.qml 1789-1797).
    function askServer() {
        if (playerController.sessionId !== "") {
            if (playerController.paused) {
                apiClient.heartbeatSession(playerController.sessionId)
            } else {
                apiClient.pollSession(playerController.sessionId)
            }
        }
    }

    // mpv's time is fed less seekOffset on a film the player seeks itself,
    // so that playerController.position is the picture's place; when the logic then moved its
    // clock (its own skip), the picture follows it. On a stream the server restarts mpv's own
    // time is fed, and a logic that seeked by itself in that call is waited for as any seek.
    function feedPosition(pos) {
        var direct = !playerController.serverSeekRequired
        // The wait for the start is watched at every read (readSurface): nothing fed during it.
        if (waitingForStart()) {
            return
        }
        // A place the person kept goes first, whatever the page is busy with: fed now, the logic's
        // own skip would go out ahead of it, with a restart and a report nobody wanted.
        if (!direct && wantedTarget >= 0) {
            return
        }
        var offset = playerController.seekOffset
        if (direct && offset > 0 && pos < offset - 1.0) {
            return
        }
        var fed = direct ? pos - offset : pos
        playerController.updateLocalPosition(fed)
        if (!playerController.active || playerController.sessionId === "") {
            return
        }
        if (direct) {
            followLogicsPlace(offset + fed)
        } else if (!sameSeconds(playerController.seekOffset, offset)) {
            // The C++ ignores a fed time while a seek is out, so only a new seek moves seekOffset.
            beginSeeking(playerController.position)
        }
    }
    // After a call into the logic on a film the player seeks itself, the picture goes to
    // the logic's place when that is not where the picture was sent (the logic's own skip).
    // Returns whether it went.
    function followLogicsPlace(sentTo) {
        if (playerController.serverSeekRequired || !playerController.active || playerController.sessionId === "") {
            return false
        }
        var place = playerController.position
        if (Math.abs(place - sentTo) <= 0.05) {
            return false
        }
        mpv.setPropertyAsync("time-pos", place)
        return true
    }

    // K1: the file has no place at the start it was given. It plays from its beginning, and the
    // logic is told so that the clock and the saved place are true. resumeStart 0 ends the wait
    // for the start, so this acts once per load.
    function playFromBeginning() {
        var endTime = pictureTime()
        k1EndTime = endTime !== null ? endTime : -1
        resumeReached = true
        resumeTimer.stop()
        resumeStart = 0
        beyondEnd = true
        backAwaited = true
        endWatches = 0
        mpv.setPropertyAsync("start", "none")
        startOptionSet = false
        mpv.setPropertyAsync("time-pos", 0)
        mpv.setPropertyAsync("pause", false)
        var hadSession = playerController.sessionId !== ""
        playerController.seek(0)
        noteLogicReset(hadSession)
        // A beginning skipped by itself moves the logic on, and the picture with it.
        backTarget = followLogicsPlace(0) ? playerController.position : 0
    }
    // After K1, a time from a second before the place K1 sent the picture to, to five seconds
    // after it, is the picture back there; kept below the time K1 read at the end, for a file
    // shorter than that.
    function backReached(pos) {
        var room = k1EndTime > backTarget ? Math.min(5, k1EndTime - backTarget - 0.01) : 5
        return pos >= backTarget - 1.0 && pos <= backTarget + room
    }
    // The start given lies at the film's end as the logic knows it: the logic's own skip to the
    // end of the credits, or a resume at the very end. An end read there is the end.
    function startIsTheEnd() {
        var length = playerController.duration
        return length > 0 && Math.abs(resumeStart - length) <= 2
    }

    // The end is told once, with a plain copy of the next episode made first.
    function finishFilm() {
        if (finished) {
            return
        }
        finished = true
        // "No answer" is never shown over a film that has ended.
        noAnswer = false
        noAnswerOf = ""
        nextAtEnd = plainCopy(playerController.upNext)
        preferencesAtEnd = plainCopy(playerController.playbackPreferences)
        endBusy()
        clearAskedTarget()
        stalled = false
        resumeTimer.stop()
        playerController.endSession()
    }

    // Whether the picture moves: a finite time that advances between two watches. `counted` is
    // false for a watch alone, which counts no stall (the stall is per read, as the classic page counted it).
    function watchPicture(counted) {
        var now = pictureTime()
        var moving = now !== null && lastPictureTime !== null && now > lastPictureTime
        lastPictureTime = now
        if (finished || !playerController.active || atEnd) {
            // A picture held at the end of the file while the countdown runs is not a stall.
            stillReads = 0
            stalled = false
            return
        }
        // A film the person paused as it opened does not move, but a time read is the picture
        // being there. The page's own pause for a seek is not the person's.
        if (!moving && now !== null && personPaused() && busy !== "" && !waitingForStart() && !backAwaited
                && loadedSession !== "" && loadedSession === playerController.sessionId) {
            stillReads = 0
            stalled = false
            pictureMoved = true
            noAnswer = false
            pictureThere()
            return
        }
        if (moving) {
            // Neither the file opening short of its start nor the picture short of K1's place
            // is the picture there.
            if (waitingForStart() || backAwaited) {
                return
            }
            stillReads = 0
            stalled = false
            if (loadedSession !== "" && loadedSession === playerController.sessionId) {
                pictureMoved = true
                noAnswer = false
                if (busy === "seeking") {
                    if (seekAnswered) {
                        endBusy()
                    }
                } else if (busy !== "" || wantedTarget >= 0) {
                    // K-C: a place kept at the limit goes when the picture comes by itself,
                    // by the ordinary road, as the panel that kept it goes.
                    pictureThere()
                }
            }
            return
        }
        if (counted === false) {
            return
        }
        if (!playerController.paused && busy === "" && pictureMoved && !serverDone) {
            stillReads += 1
            stalled = stillReads >= 2
        } else {
            stillReads = 0
            stalled = false
        }
    }

    // ---- inside ----
    function startOnce() {
        if (started || !completed || !mpv) {
            return
        }
        started = true
        applyHeaders()
        if (playerController.streamUrl !== "") {
            console.log("PlayerView ready", playerController.mode)
            loadCurrentStream("on-load")
        }
        showControls()
    }
    function loadAfterUrlChange() {
        if (!mpv) {
            return
        }
        loadCurrentStream("stream-url-changed")
    }
    // Where mpv is told to start the file: the logic's own place for a film the player seeks
    // itself, else nowhere (a stream the server restarts already begins at its place).
    function startFor() {
        if (playerController.serverSeekRequired) {
            return playerController.subtitleRestoreStart >= 0
                ? playerController.subtitleRestoreStart : 0
        }
        var place = playerController.position
        return isFinite(place) && place > 0 ? place : 0
    }
    function waitingForStart() {
        return !resumeReached && resumeStart > 0 && (!playerController.serverSeekRequired
            || (playerController.subtitleReplacementPending === true || playerController.subtitleRestoreStart >= 0))
    }
    // O1: the page waits for the picture of a load.
    function opening() {
        return busy === "starting" || busy === "again" || busy === "lower" || busy === "next" || busy === "subtitles"
    }
    // O1: a load's picture is there, and the busy state it brought ends. A place the person
    // wanted meanwhile goes now by the ordinary road, as if pressed now. Returns whether one went.
    function pictureThere() {
        if (playerController.subtitleReplacementPending === true && !replacementSubtitleReady()) return false
        var place = wantedTarget
        var asSkip = wantedSkip
        endBusy()
        if ((playerController.subtitleReplacementPending === true
                || playerController.subtitleRestoreStart >= 0)
                && typeof playerController.confirmSubtitleReplacement === "function") {
            playerController.confirmSubtitleReplacement()
        }
        // K-D: a place where the clock already is asks for nothing.
        if (place < 0 || nearClock(place)) {
            return false
        }
        if (asSkip && sameSeconds(skipTarget(), place)) {
            skipActiveSegment()
        } else {
            seekTo(place)
        }
        return true
    }
    // A seek was answered and the page waits for its new picture to move.
    function seekPictureAwaited() {
        if (busy !== "seeking" || !seekAnswered) {
            return false
        }
        var now = pictureTime()
        return !(now !== null && lastPictureTime !== null && now > lastPictureTime)
    }
    // The page pauses the picture and waits for a seek the server makes, as for the slider. A new
    // request: its own limit.
    function beginSeeking(target) {
        clearAskedTarget()
        mpv.setPropertyAsync("pause", true)
        playerController.setPaused(true)
        beginBusy("seeking")
        busyTarget = target
        seekTarget = target
        personTarget = target
        seekAnswered = false
        seekReloaded = false
    }
    // A seek that lands in a part skipped by itself makes the logic seek on at once, inside the
    // same call: the page waits for the newest target, the one whose answer counts.
    function followLogicsTarget() {
        if (busy === "seeking" && playerController.serverSeekRequired && playerController.active) {
            busyTarget = playerController.position
            seekTarget = busyTarget
        }
    }
    // S1: a seek is out and not yet answered, on a stream the server restarts.
    function seekOut() {
        return busy === "seeking" && !seekAnswered && playerController.serverSeekRequired
    }
    // S1: the newest place wanted waits for the seek out; the bar and the words show it.
    function keepWanted(seconds, fromSkip) {
        wantedTarget = seconds
        wantedSkip = fromSkip === true
        busyTarget = seconds
    }
    // K-D: a place within half a second of the logic's clock, where the picture already is.
    function nearClock(seconds) {
        return Math.abs(seconds - playerController.position) <= 0.5
    }
    // K-A: a new playback, or none: a place kept for the one before is dropped, but for the one
    // "Try again" carries, which then belongs to the playback that retry starts.
    function dropWantedOfOtherPlayback() {
        if (wantedCarried) {
            if (playerController.sessionId !== "") {
                wantedCarried = false
            }
            return
        }
        if (wantedTarget < 0) {
            return
        }
        wantedTarget = -1
        wantedSkip = false
        if (busy !== "seeking") {
            busyTarget = -1
        }
    }
    // K-C: the late answer of a seek that ran into the limit, with a place kept, is that seek's
    // answer: "seeking" again, so that the answer's handler sends the place as S1 says.
    function reviveHungSeek(sessionId, seconds) {
        if (busy !== "" || !noAnswer || noAnswerOf !== "seeking" || wantedTarget < 0
                || sessionId !== playerController.sessionId || !sameSeconds(seconds, noAnswerTarget)) {
            return
        }
        var place = wantedTarget
        var asSkip = wantedSkip
        beginBusy("seeking")
        busyTarget = place
        seekTarget = Number(seconds)
        personTarget = -1
        seekAnswered = false
        seekReloaded = false
        keepWanted(place, asSkip)
    }
    // S1: the seek out was answered (it worked or was refused): the place wanted goes now, as a
    // skip when it came from Skip and the logic still offers that skip there. The answers are
    // heard only while "seeking", and the server's end and a playback found gone end that first.
    function sendWanted() {
        var value = wantedTarget
        var asSkip = wantedSkip && sameSeconds(skipTarget(), value)
        beginSeeking(value)
        if (asSkip) {
            playerController.skipActiveSegment()
        } else {
            playerController.seek(value)
        }
        followLogicsTarget()
    }
    // A change of address within the same playback that the page did not wait for (after a
    // refusal the logic goes back to an older seek's place, with its address): a seek's reload,
    // toward the logic's place, already answered.
    function seekReload() {
        beginBusy("seeking")
        busyTarget = playerController.position
        seekTarget = busyTarget
        personTarget = -1
        seekAnswered = true
        seekReloaded = true
        // The person's own place was reached after all: nothing was refused that they asked for.
        if (refusedSeekTarget >= 0 && sameSeconds(refusedSeekTarget, busyTarget)) {
            clearRefusedSeek()
        }
    }
    // Where a skip will seek to, or -1 when it will not (PlayerController::skipActiveSegment).
    function skipTarget() {
        var segment = playerController.activeSkipSegment
        if (!playerController.active || !segment || Object.keys(segment).length === 0) {
            return -1
        }
        var keys = ["end_seconds", "endSeconds"]
        for (var i = 0; i < keys.length; ++i) {
            var value = segment[keys[i]]
            if (value === undefined || value === null) {
                continue
            }
            var n = typeof value === "number" ? value
                : typeof value === "boolean" ? (value ? 1 : 0)
                : typeof value === "string" && value.trim() !== "" ? Number(value.trim())
                : NaN
            if (isFinite(n)) {
                return n > playerController.position ? n : -1
            }
        }
        return -1
    }
    // A stream was given to the surface: the picture is watched from here, and a new playback
    // is "starting" unless the page is already busy with what brought it.
    function watchLoad(start) {
        resumeStart = start
        resumeReached = start <= 0
        resumeTries = 0
        if (start > 0) {
            resumeTimer.restart()
        } else {
            resumeTimer.stop()
        }
        lastPictureTime = null
        stillReads = 0
        stalled = false
        pictureMoved = false
        atEnd = false
        beyondEnd = false
        backAwaited = false
        backTarget = 0
        k1EndTime = -1
        endWatches = 0
        freshLoad = true
        var samePlayback = loadedSession !== "" && loadedSession === playerController.sessionId
        loadedSession = playerController.sessionId
        if (busy === "seeking") {
            if (seekAnswered) {
                seekReloaded = true
            } else {
                // An older answer's reload while the place wanted is out: the page's pause holds.
                mpv.setPropertyAsync("pause", true)
            }
        } else if (busy === "" && samePlayback) {
            seekReload()
        } else if (busy === "") {
            // A place carried to this playback through a limit (K-A) waits for its picture.
            var place = wantedTarget
            var asSkip = wantedSkip
            beginBusy("starting")
            if (place >= 0) {
                keepWanted(place, asSkip)
            }
        }
        // T-A: both counts start afresh from the load, so the thrown-away watch comes a watch
        // period after it, and no deciding read or watch comes sooner than one after that.
        if (positionTimer.running) {
            positionTimer.restart()
        }
        if (watchTimer.running) {
            watchTimer.restart()
        }
    }
    // mpv's own time, or null while it has none: a time-pos of null is not a time of 0 here.
    function pictureTime() {
        if (!mpv) {
            return null
        }
        var value = mpv.getProperty("time-pos")
        return typeof value === "number" && isFinite(value) ? value : null
    }
    function beginBusy(kind) {
        noAnswer = false
        noAnswerOf = ""
        noAnswerHeld = false
        busy = kind
        wantedTarget = -1
        wantedSkip = false
        wantedCarried = false
        noAnswerTarget = -1
        limitTimer.restart()
        holdLimit()
    }
    function endBusy() {
        busy = ""
        busyTarget = -1
        seekTarget = -1
        personTarget = -1
        wantedTarget = -1
        wantedSkip = false
        wantedCarried = false
        seekAnswered = false
        seekReloaded = false
        limitTimer.stop()
    }
    // The person paused the playback that is on. The page pauses the picture itself for a seek
    // the server makes, and that pause is not the person's.
    function personPaused() {
        return playerController.paused && playerController.active && busy !== "seeking"
    }
    // The limit does not count while the person has paused; it starts again from the full
    // minute when they play.
    function holdLimit() {
        if (busy === "") {
            return
        }
        if (personPaused()) {
            limitTimer.stop()
        } else if (!limitTimer.running) {
            limitTimer.restart()
        }
    }
    function clearAskedTarget() {
        askedTarget = -1
        shownTargetTimer.stop()
    }
    // The logic resets itself inside a call when the next episode begins (play now, or the
    // countdown's end): the playback is gone and the page neither asked to stop nor saw the end.
    function noteLogicReset(hadSession) {
        if (hadSession && playerController.sessionId === "" && playerController.sessionState === ""
                && !leaving && !finished) {
            beginBusy("next")
        }
    }
    // The same, for a reset the logic made outside the page's calls, told a turn later: by then
    // a retry says "retrying" and a next episode that failed at once says "error".
    function afterReset() {
        if (busy === "" && resetHadNext && playerController.sessionId === "" && playerController.sessionState === ""
                && !leaving && !finished) {
            beginBusy("next")
        }
    }
    // The one check for "is a next episode offered", for the logic's own (upNext) and for the
    // copy kept at the end, as PlayerController::upNextAvailable decides.
    function nextOffered(next) {
        if (!next || next.available !== true) {
            return false
        }
        var episodeId = String(next.episode_id || next.episodeId || "").trim()
        var mediaItemId = String(next.media_item_id || next.mediaItemId || next.series_id || next.seriesId || "").trim()
        return episodeId !== "" && mediaItemId !== ""
    }
    function upNextOffered() {
        return nextOffered(playerController.upNext)
    }
    function newPlayback() {
        // A new playback plays again, also on a page the runner's stop left up.
        leaving = false
        finished = false
        nextAtEnd = ({})
        preferencesAtEnd = ({})
        noAnswer = false
        noAnswerOf = ""
        clearRefusedSeek()
        clearAskedTarget()
        atEnd = false
        subtitleRestarting = false
    }
    // A row with the words shown for it. `rows` is the row's whole list, so that PlayerText never
    // gives two rows of it the same words.
    function withWords(row, rows) {
        var words = row.label
        if (playerText && typeof playerText.trackWords === "function") {
            words = String(playerText.trackWords(row, row.channels, rows))
        }
        var out = Object.assign({}, row)
        out.words = words
        return out
    }
    function rowsWithWords(rows) {
        var out = []
        for (var i = 0; i < rows.length; i++) {
            out.push(withWords(rows[i], rows))
        }
        return out
    }
    // Whether a list holds exactly these rows, every role of each.
    function sameRows(model, rows) {
        if (model.count !== rows.length) {
            return false
        }
        for (var i = 0; i < rows.length; i++) {
            var held = model.get(i)
            for (var key in rows[i]) {
                if (held[key] !== rows[i][key]) {
                    return false
                }
            }
        }
        return true
    }
    function plainCopy(value) {
        if (value === undefined || value === null) {
            return ({})
        }
        return JSON.parse(JSON.stringify(value))
    }
    function sameSeconds(a, b) {
        var x = Number(a) + 1
        var y = Number(b) + 1
        return Math.abs(x - y) * 1000000000000 <= Math.min(Math.abs(x), Math.abs(y))
    }

    // ---- the timers ----
    readonly property Timer positionTimer: Timer {
        interval: root.readMs
        // A playback the server ended is not read any more.
        running: playerController.active && !root.serverDone
        repeat: true
        onTriggered: root.readPlayback()
    }
    // T2: while a picture is awaited the surface is watched every watchMs, so that the disc goes
    // soon after the picture moves; only the 500 ms timer feeds the logic.
    readonly property Timer watchTimer: Timer {
        interval: root.watchMs
        running: root.mpv !== null && playerController.active && !root.serverDone && root.pictureAwaited
        repeat: true
        onTriggered: root.watchSurface()
    }
    readonly property Timer sessionTimer: Timer {
        interval: root.askMs
        // Nor asked about.
        running: playerController.active && !root.serverDone
        repeat: true
        onTriggered: root.askServer()
    }
    readonly property Timer countdownTimer: Timer {
        interval: root.countdownMs
        repeat: true
        running: playerController.upNextPromptVisible
            && playerController.upNextCountdownRemaining >= 0
            && !playerController.paused
            && !root.serverDone
        onTriggered: {
            var hadSession = playerController.sessionId !== ""
            playerController.tickUpNextCountdown()
            root.noteLogicReset(hadSession)
        }
    }
    readonly property Timer trackRefreshTimer: Timer {
        interval: 900
        repeat: false
        onTriggered: {
            // Nothing for a playback that is over (a film that ended within this time).
            if (root.mpv && playerController.active) {
                root.refreshTracks()
            }
        }
    }
    readonly property Timer trackRereadTimer: Timer {
        interval: root.rereadMs
        running: playerController.active
        repeat: true
        onTriggered: {
            if (root.mpv) {
                root.refreshTracks()
            }
        }
    }
    readonly property Timer subtitleVerifyTimer: Timer {
        interval: root.verifyMs
        repeat: false
        onTriggered: {
            if (root.pendingSubtitleSid < 0 || !root.mpv) {
                return
            }
            var current = root.mpv.getProperty("sid")
            if (String(current) === String(root.pendingSubtitleSid)) {
                console.log("SUB_VERIFY", "ok sid=" + current)
                root.pendingSubtitleSid = -1
                root.subtitleSwitchAttempts = 0
                return
            }
            root.subtitleSwitchAttempts += 1
            console.log("SUB_VERIFY", "mismatch sid=" + current, "target=" + root.pendingSubtitleSid, "attempt=" + root.subtitleSwitchAttempts)
            root.pendingSubtitleSid = -1
        }
    }
    readonly property Timer subtitleReloadTimer: Timer {
        interval: root.reloadMs
        repeat: false
        onTriggered: {
            if (!root.subtitleReloadPending) {
                return
            }
            root.subtitleReloadPending = false
            // A late timer starts nothing once the film ran out or the server ended it.
            if (!playerController.active || root.finished || root.serverDone) {
                return
            }
            playerController.recordAutomationEvent("subtitle_replan_requested", {
                position_seconds: playerController.position
            })
            // This restart keeps the person's choice.
            root.subtitleRestarting = true
            root.clearRefusedSeek()
            root.beginBusy("subtitles")
            playerController.retryFromCurrentPosition()
        }
    }
    // The limit: no busy state waits without end.
    readonly property Timer limitTimer: Timer {
        interval: root.limitMs
        repeat: false
        onTriggered: {
            if (root.busy === "" || root.personPaused()) {
                return
            }
            if (playerController.subtitleReplacementPending === true
                    && playerController.restoreSubtitleReplacement()) {
                return
            }
            var kind = root.busy
            var place = root.wantedTarget
            var asSkip = root.wantedSkip
            var target = root.seekTarget
            var carried = root.wantedCarried
            root.endBusy()
            root.noAnswerTarget = kind === "seeking" ? target : -1
            root.noAnswerOf = kind
            // Before noAnswer, so the panel is made with it.
            root.noAnswerHeld = playerController.sessionId !== ""
            root.noAnswer = true
            root.stalled = false
            // The place wanted is kept, for "Try again".
            if (place >= 0) {
                root.keepWanted(place, asSkip)
                // K-A: a carried place whose retry's playback is not held yet stays carried to it.
                root.wantedCarried = carried && playerController.sessionId === ""
            }
        }
    }
    // When mpv has not reached the start within five seconds it is told once
    // more; within five more, the picture's own place is taken for the truth.
    readonly property Timer resumeTimer: Timer {
        interval: root.resumeWaitMs
        repeat: false
        onTriggered: {
            if (!root.waitingForStart() || !playerController.active) {
                return
            }
            if (root.resumeTries === 0) {
                root.resumeTries = 1
                root.mpv.setPropertyAsync("time-pos", root.resumeStart)
                restart()
                return
            }
            var now = root.pictureTime()
            if (now === null) {
                // No time yet: the file is not open, and 0 is not its place. Look again later.
                restart()
                return
            }
            root.resumeTries = 2
            root.resumeReached = true
            var hadSession = playerController.sessionId !== ""
            playerController.seek(now)
            root.noteLogicReset(hadSession)
            // The picture follows the logic's own skip from there.
            root.followLogicsPlace(now)
        }
    }
    // How long a refused seek is told.
    readonly property Timer seekNoticeTimer: Timer {
        interval: root.seekNoticeMs
        repeat: false
        onTriggered: root.refusedSeekTarget = -1
    }
    readonly property Timer bitmapSeekRetry: Timer {
        interval: 1000
        onTriggered: root.requestBitmapSeekPreparation()
    }
    // How long the scrubber waits for mpv to reach a place the player seeks itself.
    readonly property Timer shownTargetTimer: Timer {
        interval: root.shownTargetMs
        repeat: false
        onTriggered: root.askedTarget = -1
    }

    Component.onCompleted: {
        completed = true
        startOnce()
    }
    onMpvChanged: startOnce()

    Connections {
        target: apiClient
        ignoreUnknownSignals: true
        function onAuthTokenChanged() {
            if (root.mpv) {
                root.applyHeaders()
            }
        }
        function onSessionPolled(info) {
            playerController.applySessionPoll(info)
        }
        function onPlaybackExtrasReceived(sessionId, operation, data) {
            if (operation === "bitmap-seek-preparation" && sessionId === playerController.sessionId
                    && root.bitmapSeekRequestedTarget >= 0
                    && root.sameSeconds(Number(data.position_seconds), root.bitmapSeekRequestedTarget))
                root.bitmapSeekPreparationAnswered(data)
        }
        function onPlaybackExtrasFailed(sessionId, operation, message) {
            if (operation === "bitmap-seek-preparation" && sessionId === playerController.sessionId)
                root.bitmapSeekPreparationAnswered(null)
        }
        function onBitmapSeekPreparationRequired(sessionId, seconds) {
            if (sessionId !== playerController.sessionId || root.bitmapSeekPreparing || root.finished || root.serverDone
                    || !root.sameSeconds(seconds, root.bitmapCommitTarget)
                    || playerController.seekRevision() !== root.bitmapCommitRevision) return
            root.bitmapCommitTarget = -1
            root.bitmapTrackReady = false
            root.clearRefusedSeek()
            root.mpv.setPropertyAsync("pause", root.bitmapCommitPaused)
            playerController.setPaused(root.bitmapCommitPaused)
            root.seekTo(seconds)
        }
        // The seek the page is busy with has been answered: it ends when the picture moves.
        function onSeekCompleted(sessionId, seconds) {
            if (sessionId === playerController.sessionId && root.sameSeconds(seconds, root.bitmapCommitTarget))
                root.bitmapCommitTarget = -1
            root.reviveHungSeek(sessionId, seconds)
            if (root.busy === "seeking" && sessionId === playerController.sessionId
                    && root.sameSeconds(seconds, root.seekTarget)) {
                // A place wanted that is the place just reached would restart for nothing;
                // K-D: so would one within half a second of the clock.
                if (root.wantedTarget >= 0
                        && (root.sameSeconds(root.wantedTarget, seconds) || root.nearClock(root.wantedTarget))) {
                    root.wantedTarget = -1
                    root.wantedSkip = false
                }
                // S1: the place wanted meanwhile goes now; this answer's reload is not its end.
                if (root.wantedTarget >= 0) {
                    root.sendWanted()
                    return
                }
                // The reload that follows forgets the last picture time (watchLoad).
                root.seekAnswered = true
            }
        }
        function onSeekFailed(sessionId, error, seconds) {
            root.reviveHungSeek(sessionId, seconds)
            if (root.busy === "seeking" && sessionId === playerController.sessionId
                    && root.sameSeconds(seconds, root.seekTarget)) {
                if (root.wantedTarget >= 0 && root.sameSeconds(root.wantedTarget, seconds)) {
                    // The place just refused is told, and not asked for again at once.
                    root.wantedTarget = -1
                    root.wantedSkip = false
                } else if (root.wantedTarget >= 0
                           && Math.abs(root.wantedTarget - playerController.position) <= 0.5) {
                    // The clock is back where the place wanted is; nothing the person
                    // still wants was refused.
                    root.endBusy()
                    return
                } else if (root.wantedTarget >= 0) {
                    root.sendWanted()
                    return
                }
                // The notice names the place the person asked for, not the logic's own skip.
                var asked = root.personTarget >= 0 ? root.personTarget : Number(seconds)
                root.endBusy()
                root.refusedSeekTarget = asked
                root.seekNoticeTimer.restart()
            }
        }
        // The server no longer holds this playback.
        function onPlaybackSessionGone(sessionId) {
            if (sessionId !== "" && sessionId === playerController.sessionId) {
                root.endBusy()
                root.clearRefusedSeek()
                root.stalled = false
                // The server answered; its end is told, not "no answer".
                root.noAnswer = false
                root.noAnswerOf = ""
            }
        }
    }

    Timer {
        interval: 15000
        running: playerController.subtitleReplacementPending === true
        onTriggered: playerController.restoreSubtitleReplacement()
    }

    Connections {
        target: root.mpv
        ignoreUnknownSignals: true
        function onVodFileLoaded() {
            if (!root.mpv || root.loadedSession !== playerController.sessionId
                    || String(root.mpv.getProperty("path")) !== playerController.streamUrl) return
            root.replacementFileLoaded = true
            if (playerController.subtitleUrl) {
                root.mpv.setPropertyAsync("sub-visibility", true)
                root.mpv.commandAsync(["sub-add", playerController.subtitleUrl, "select"])
            }
            root.refreshTracks()
        }
    }

    Connections {
        target: playerController
        function onSessionIdChanged() {
            root.cancelBitmapSeek()
            root.bitmapSeekRequestedTarget = -1
            root.bitmapCommitTarget = -1
            root.bitmapTrackReady = false
            root.userSelectedAudio = false
            // The page's own subtitle restart keeps the person's choice.
            if (!root.subtitleRestarting) {
                root.userSelectedSubtitle = false
            }
            root.ensureEnglishDefaultForSession()
            root.dropWantedOfOtherPlayback()
            if (playerController.sessionId !== "") {
                root.newPlayback()
            } else {
                root.resetHadNext = root.upNextOffered()
                Qt.callLater(root.afterReset)
            }
        }
        function onStreamUrlChanged() {
            if (!root.started) {
                return
            }
            if (playerController.streamUrl === "") {
                return
            }
            // An older seek's address, given back after a refusal, is not loaded
            // for a playback the server has already said ended or failed.
            if (root.serverDone) {
                return
            }
            console.log("Stream URL changed", playerController.mode)
            root.mpv.commandAsync(["stop"])
            Qt.callLater(root.loadAfterUrlChange)
        }
        function onActiveChanged() {
            if (!playerController.active) {
                // The last picture of a finished film stays.
                if (!root.finished && root.mpv) {
                    root.mpv.commandAsync(["stop"])
                }
                root.resetTrackState()
                root.trackRefreshTimer.stop()
                root.stalled = false
                root.clearAskedTarget()
            }
            root.holdLimit()
        }
        function onPausedChanged() {
            root.showControls()
            root.holdLimit()
        }
        // Today each second of the countdown showed the controls again, which is what kept the
        // card on screen. The card now stands by itself, so the countdown wakes nothing.
        function onUpNextChanged() {
        }
        function onSessionStateChanged() {
            if (playerController.sessionState === "ended" || playerController.sessionState === "error") {
                if (playerController.subtitleReplacementPending === true
                        && playerController.restoreSubtitleReplacement()) {
                    Qt.callLater(root.loadAfterUrlChange)
                    return
                }
                if (root.mpv) {
                    root.mpv.commandAsync(["stop"])
                }
                root.endBusy()
                root.stalled = false
                root.resumeTimer.stop()
                root.clearAskedTarget()
                // The server's own word replaces "no answer", for "ended" as for "error".
                root.noAnswer = false
                root.noAnswerOf = ""
                if (playerController.sessionState === "error") {
                    root.subtitleRestarting = false
                    root.clearRefusedSeek()
                }
            }
        }
    }
}
