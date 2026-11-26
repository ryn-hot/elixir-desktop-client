import QtQuick
import ".."

// The Playback group: how videos play for the person signed in.
//
// The first section is kept on this computer and is saved the moment it is set. The other three
// are the person's own, kept on the server: they show once the server has said what they are,
// each change is one request, and "Saved" appears beside the row that was changed.
SettingsPane {
    id: root
    groupId: "playback"
    readonly property Item store: page !== null ? page.playback : null
    readonly property bool ready: store !== null && store.loaded
    onShown: page.playback.load()
    // With Original the server leaves a file alone on the home network, limits or not.
    readonly property string onlyAway: "With Original, this applies only when you are away from home."

    // A skip row: one of the three choices for one kind of part.
    component SkipRow: Setting {
        id: skipRow
        property string kind: ""
        ask: skipAsk
        Ask { id: skipAsk; failWords: "Could not save." }
        Select {
            objectName: "skipChoice:" + skipRow.kind
            width: 210
            label: skipRow.title
            options: root.store !== null ? root.store.skipOptions : []
            value: root.store !== null ? root.store.skip[skipRow.kind] : "prompt"
            placeholder: root.store !== null ? root.store.skipWords : ""       // for a value that is none of the three
            busy: skipAsk.busy
            onPicked: function(wanted) { skipAsk.run(function() { root.store.setSkip(skipRow.kind, wanted) }) }
        }
    }

    SettingsSection {
        name: "on-this-computer"
        Setting {
            id: qualityRow
            name: "playback.quality"
            savesHere: true
            Select {
                objectName: "qualityChoice"
                width: 210
                label: qualityRow.title
                options: root.store !== null ? root.store.qualityOptions : []
                value: root.store !== null ? root.store.quality : "original"
                onPicked: function(wanted) { root.store.setQuality(wanted); qualityRow.noteSaved() }
            }
        }
        Setting {
            id: sizeRow
            name: "playback.max-size"
            savesHere: true
            detail: root.store !== null && root.store.quality === "original" && root.store.maxSize !== "unlimited" ? root.onlyAway : ""
            Select {
                objectName: "sizeChoice"
                width: 210
                label: sizeRow.title
                options: root.store !== null ? root.store.sizeOptions : []
                value: root.store !== null ? root.store.maxSize : "unlimited"
                onPicked: function(wanted) { root.store.setMaxSize(wanted); sizeRow.noteSaved() }
            }
        }
        Setting {
            id: speedRow
            name: "playback.max-speed"
            savesHere: true
            detail: root.store !== null && root.store.quality === "original" && root.store.maxSpeed > 0 ? root.onlyAway : ""
            Select {
                objectName: "speedChoice"
                width: 210
                label: speedRow.title
                options: root.store !== null ? root.store.speedOptions : []
                value: root.store !== null ? root.store.maxSpeed : 0
                onPicked: function(wanted) { root.store.setMaxSpeed(wanted); speedRow.noteSaved() }
            }
        }
    }

    LoadNotice {
        loading: root.store !== null && root.store.loading
        failed: root.store !== null && root.store.failed && !root.store.loaded
        loadingWords: "Loading your skipping and next-episode settings…"
        failedWords: "Could not load your skipping and next-episode settings."
        detail: root.store !== null ? root.store.failure : ""
        onAgain: root.store.load()
    }

    SettingsSection {
        name: "skipping"
        SkipRow { name: "playback.skip-intro"; kind: "intro"; when: root.ready }
        SkipRow { name: "playback.skip-recap"; kind: "recap"; when: root.ready }
        SkipRow { name: "playback.skip-preview"; kind: "preview"; when: root.ready }
        SkipRow { name: "playback.skip-credits"; kind: "credits"; when: root.ready }
        SkipRow { name: "playback.skip-outro"; kind: "outro"; when: root.ready }
    }

    SettingsSection {
        name: "next-episode"
        Setting {
            id: autoplayRow
            name: "playback.autoplay"
            when: root.ready
            ask: autoplayAsk
            detail: root.ready && root.store.autoplayBlocked ? "The next episode will not start by itself, because a limit below is set to 0." : ""
            detailTone: "attention"
            Ask { id: autoplayAsk; failWords: "Could not save." }
            Toggle {
                objectName: "autoplaySwitch"
                label: autoplayRow.title
                checked: root.ready && root.store.autoplay
                busy: autoplayAsk.busy; working: autoplayAsk.slow
                onAsked: function(wanted) { autoplayAsk.run(function() { root.store.setAutoplay(wanted) }) }
            }
        }
        Setting {
            id: waitRow
            name: "playback.autoplay-wait"
            when: root.ready
            ask: waitAsk
            Ask { id: waitAsk; failWords: "Could not save." }
            NumberBox {
                objectName: "autoplayWait"
                label: waitRow.title
                from: 0; to: 120; unit: "seconds"; unitWidth: 56
                value: root.ready ? root.store.autoplayWait : 10
                busy: waitAsk.busy
                onCommitted: function(wanted) { waitAsk.run(function() { root.store.setAutoplayWait(wanted) }) }
            }
        }
        Setting {
            id: countRow
            name: "playback.autoplay-count"
            when: root.ready
            ask: countAsk
            Ask { id: countAsk; failWords: "Could not save." }
            NumberBox {
                objectName: "autoplayCount"
                label: countRow.title
                from: 1; to: 20; unit: "episodes"; unitWidth: 56
                words: function(saved) { return saved === 0 ? "0: none" : "" }
                value: root.ready ? root.store.autoplayCount : 3
                busy: countAsk.busy
                onCommitted: function(wanted) { countAsk.run(function() { root.store.setAutoplayCount(wanted) }) }
            }
        }
        Setting {
            id: timeRow
            name: "playback.autoplay-time"
            when: root.ready
            ask: timeAsk
            Ask { id: timeAsk; failWords: "Could not save." }
            NumberBox {
                objectName: "autoplayTime"
                label: timeRow.title
                from: 5; to: 1440; step: 15; unit: "minutes"; unitWidth: 56
                words: function(saved) { return root.store !== null ? root.store.minutesWords(saved) : "" }
                value: root.ready ? root.store.autoplayMinutes : 180
                busy: timeAsk.busy
                onCommitted: function(wanted) { timeAsk.run(function() { root.store.setAutoplayMinutes(wanted) }) }
            }
        }
    }

    SettingsSection {
        name: "finding-intros-and-credits"
        Setting {
            id: lookupShowsRow
            name: "playback.lookup-shows"
            when: root.ready
            ask: lookupShowsAsk
            Ask { id: lookupShowsAsk; failWords: "Could not save." }
            Toggle {
                objectName: "lookupShowsSwitch"
                label: lookupShowsRow.title
                checked: root.ready && root.store.lookupShows
                busy: lookupShowsAsk.busy; working: lookupShowsAsk.slow
                onAsked: function(wanted) { lookupShowsAsk.run(function() { root.store.setLookup("theintrodb", wanted) }) }
            }
        }
        Setting {
            id: lookupAnimeRow
            name: "playback.lookup-anime"
            when: root.ready
            ask: lookupAnimeAsk
            Ask { id: lookupAnimeAsk; failWords: "Could not save." }
            Toggle {
                objectName: "lookupAnimeSwitch"
                label: lookupAnimeRow.title
                checked: root.ready && root.store.lookupAnime
                busy: lookupAnimeAsk.busy; working: lookupAnimeAsk.slow
                onAsked: function(wanted) { lookupAnimeAsk.run(function() { root.store.setLookup("aniskip", wanted) }) }
            }
        }
    }
}
