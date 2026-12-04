import QtQuick

// The Settings screen's groups, sections and rows, by name: one list for the page, the groups
// and the search. A row's title and help line are written here and nowhere else, so what the
// search finds is what the screen shows.
//
//   who    who the row is for: you (anyone signed in) | admin (may change settings) | owner |
//          live (may manage Live TV) | live-owner (the owner who may also manage Live TV and
//          change settings) | live-setup (may use some part of Live TV set-up) | scan (may scan
//          the library). The page shows a row only to them.
//   was    the words the classic Settings screen used for the same thing. Never shown; a search
//          for an old name still finds the row.
//   ids    the feature records of the classic screen that the row takes over.
QtObject {
    readonly property var groups: [
        {
            "id": "library",
            "title": "Library & folders",
            "icon": "folder",
            "tone": "#0A84FF",
            "summary": "Look for new movies and shows",
            "live": false,
            "subtitle": "Find what you have added",
            "saves": false,
            "rare": false,
            "sections": [
                {
                    "id": "your-library",
                    "title": "Your library",
                    "note": "",
                    "rows": [
                        "library.scan"
                    ]
                }
            ]
        },
        {
            "id": "playback",
            "title": "Playback",
            "icon": "play",
            "tone": "#7D7AFF",
            "summary": "Quality, skipping and the next episode",
            "live": false,
            "subtitle": "How videos play for you",
            "saves": true,
            "rare": false,
            "sections": [
                {
                    "id": "on-this-computer",
                    "title": "On this computer",
                    "note": "Kept on this computer, for whoever uses it.",
                    "rows": [
                        "playback.quality",
                        "playback.max-size",
                        "playback.max-speed"
                    ]
                },
                {
                    "id": "skipping",
                    "title": "Skipping",
                    "note": "Yours, on every device you sign in on.",
                    "rows": [
                        "playback.skip-intro",
                        "playback.skip-recap",
                        "playback.skip-preview",
                        "playback.skip-credits",
                        "playback.skip-outro"
                    ]
                },
                {
                    "id": "next-episode",
                    "title": "Next episode",
                    "note": "",
                    "rows": [
                        "playback.autoplay",
                        "playback.autoplay-wait",
                        "playback.autoplay-count",
                        "playback.autoplay-time"
                    ]
                },
                {
                    "id": "finding-intros-and-credits",
                    "title": "Finding intros and credits",
                    "note": "",
                    "rows": [
                        "playback.lookup-shows",
                        "playback.lookup-anime"
                    ]
                }
            ]
        },
        {
            "id": "privacy",
            "title": "Downloads & privacy",
            "icon": "shield",
            "tone": "#28B14C",
            "summary": "How downloads stay private",
            "live": true,
            "subtitle": "How downloads stay private",
            "saves": true,
            "rare": false,
            "sections": [
                {
                    "id": "protection",
                    "title": "Protection",
                    "note": "",
                    "rows": [
                        "privacy.status",
                        "privacy.way",
                        "privacy.vpns",
                        "privacy.add-vpn"
                    ]
                },
                {
                    "id": "downloads",
                    "title": "Downloads",
                    "note": "",
                    "rows": [
                        "privacy.streams",
                        "privacy.language"
                    ]
                },
                {
                    "id": "download-apps",
                    "title": "Download apps",
                    "note": "",
                    "rows": [
                        "privacy.speed",
                        "privacy.download-apps"
                    ]
                }
            ]
        },
        {
            "id": "sources",
            "title": "Add-ons & sources",
            "icon": "grid",
            "tone": "#A46BF0",
            "summary": "What Elixir can find, and where it looks",
            "live": true,
            "subtitle": "What Elixir can find, and where it looks",
            "saves": true,
            "rare": false,
            "sections": [
                {
                    "id": "add-ons",
                    "title": "Add-ons",
                    "note": "",
                    "rows": [
                        "sources.manage",
                        "sources.check"
                    ]
                },
                {
                    "id": "your-sources",
                    "title": "Your sources",
                    "note": "",
                    "rows": [
                        "sources.list"
                    ]
                },
                {
                    "id": "where-new-titles-come-from",
                    "title": "Where new titles come from",
                    "note": "One choice for the whole server.",
                    "rows": [
                        "sources.movies",
                        "sources.series",
                        "sources.anime"
                    ]
                },
                {
                    "id": "the-add-on-store",
                    "title": "The add-on store",
                    "note": "",
                    "rows": [
                        "sources.store",
                        "sources.store-vpn",
                        "sources.store-help",
                        "sources.store-limit",
                        "sources.store-paid",
                        "sources.store-file",
                        "sources.store-details"
                    ]
                }
            ]
        },
        {
            "id": "people",
            "title": "People & profiles",
            "icon": "user",
            "tone": "#E0569B",
            "summary": "Who is signed in on this computer",
            "live": true,
            "subtitle": "Who is signed in on this computer",
            "saves": false,
            "rare": false,
            "sections": [
                {
                    "id": "signing-in",
                    "title": "Signing in",
                    "note": "",
                    "rows": [
                        "people.sign-out",
                        "people.online",
                        "people.online-sign-out"
                    ]
                }
            ]
        },
        {
            "id": "server",
            "title": "This server",
            "icon": "globe",
            "tone": "#2FA8C8",
            "summary": "The server this app talks to",
            "live": true,
            "subtitle": "The server this app talks to",
            "saves": false,
            "rare": false,
            "sections": [
                {
                    "id": "connection",
                    "title": "Connection",
                    "note": "",
                    "rows": [
                        "server.address",
                        "server.reach"
                    ]
                },
                {
                    "id": "other-servers",
                    "title": "Other servers",
                    "note": "",
                    "rows": [
                        "server.home",
                        "server.account"
                    ]
                },
                {
                    "id": "what-this-server-can-do",
                    "title": "What this server can do",
                    "note": "",
                    "rows": [
                        "server.graphics",
                        "server.anime",
                        "server.anime-anyway"
                    ]
                },
                {
                    "id": "live-tv",
                    "title": "Live TV",
                    "note": "",
                    "rows": [
                        "server.live-setup",
                        "server.live-protect"
                    ]
                }
            ]
        },
        {
            "id": "advanced",
            "title": "Advanced",
            "icon": "sliders",
            "tone": "#7C7F8A",
            "summary": "For when something needs fixing",
            "live": false,
            "subtitle": "For when something needs fixing",
            "saves": false,
            "rare": true,
            "sections": [
                {
                    "id": "vpn-check-up",
                    "title": "VPN check-up",
                    "note": "",
                    "rows": [
                        "advanced.checks",
                        "advanced.changes",
                        "advanced.repair",
                        "advanced.port",
                        "advanced.port-match"
                    ]
                },
                {
                    "id": "where-each-download-goes",
                    "title": "Where each download goes",
                    "note": "",
                    "rows": [
                        "advanced.routes",
                        "advanced.default-app"
                    ]
                },
                {
                    "id": "playing-now",
                    "title": "Playing now",
                    "note": "",
                    "rows": [
                        "advanced.playing"
                    ]
                },
                {
                    "id": "graphics-card",
                    "title": "Graphics card",
                    "note": "",
                    "rows": [
                        "advanced.graphics-check"
                    ]
                },
                {
                    "id": "this-app",
                    "title": "This app",
                    "note": "",
                    "rows": [
                        "advanced.online-address",
                        "advanced.formats"
                    ]
                }
            ]
        }
    ]

    readonly property var rows: ({
        "library.scan": {
            "group": "library",
            "section": "your-library",
            "title": "Look for new files",
            "help": "Checks your library folders again. The folders themselves are set on the server.",
            "who": "scan",
            "was": "",
            "ids": []
        },
        "playback.quality": {
            "group": "playback",
            "section": "on-this-computer",
            "title": "Video quality",
            "help": "Original plays files as they are when you are at home. Automatic and Fixed keep to the two limits below.",
            "who": "you",
            "was": "Quality: Original / Automatic / Fixed",
            "ids": [
                "SET-195"
            ]
        },
        "playback.max-size": {
            "group": "playback",
            "section": "on-this-computer",
            "title": "Largest picture size",
            "help": "Limit videos to a smaller picture, for a slow connection or a small screen.",
            "who": "you",
            "was": "Max resolution: 720p / 1080p / 1440p / 2160p / unlimited",
            "ids": [
                "SET-196"
            ]
        },
        "playback.max-speed": {
            "group": "playback",
            "section": "on-this-computer",
            "title": "Highest streaming speed",
            "help": "Keeps each video below this speed. Leave at No limit unless videos keep stopping to load.",
            "who": "you",
            "was": "Max bitrate (bps, 0 unlimited)",
            "ids": [
                "SET-197"
            ]
        },
        "playback.skip-intro": {
            "group": "playback",
            "section": "skipping",
            "title": "Intros",
            "help": "The opening of an episode.",
            "who": "you",
            "was": "Intro",
            "ids": [
                "SET-130"
            ]
        },
        "playback.skip-recap": {
            "group": "playback",
            "section": "skipping",
            "title": "Recaps",
            "help": "The \"previously on\" part at the start.",
            "who": "you",
            "was": "Recap",
            "ids": [
                "SET-131"
            ]
        },
        "playback.skip-preview": {
            "group": "playback",
            "section": "skipping",
            "title": "Previews",
            "help": "The look ahead at the next episode.",
            "who": "you",
            "was": "Preview",
            "ids": [
                "SET-132"
            ]
        },
        "playback.skip-credits": {
            "group": "playback",
            "section": "skipping",
            "title": "Credits",
            "help": "The end credits.",
            "who": "you",
            "was": "Credits",
            "ids": [
                "SET-133"
            ]
        },
        "playback.skip-outro": {
            "group": "playback",
            "section": "skipping",
            "title": "Ending songs",
            "help": "The closing song of an episode, common in anime.",
            "who": "you",
            "was": "Outro",
            "ids": [
                "SET-134"
            ]
        },
        "playback.autoplay": {
            "group": "playback",
            "section": "next-episode",
            "title": "Play the next episode automatically",
            "help": "When an episode ends, the next one starts after a short wait.",
            "who": "you",
            "was": "Up Next autoplay",
            "ids": [
                "SET-135"
            ]
        },
        "playback.autoplay-wait": {
            "group": "playback",
            "section": "next-episode",
            "title": "Wait before the next episode",
            "help": "Seconds before the next episode starts.",
            "who": "you",
            "was": "Countdown",
            "ids": [
                "SET-136"
            ]
        },
        "playback.autoplay-count": {
            "group": "playback",
            "section": "next-episode",
            "title": "Stop after this many episodes",
            "help": "Stops starting the next one after this many in a row, in case you fell asleep.",
            "who": "you",
            "was": "Max consecutive",
            "ids": [
                "SET-137"
            ]
        },
        "playback.autoplay-time": {
            "group": "playback",
            "section": "next-episode",
            "title": "Stop after this long",
            "help": "Stops starting the next one once you have watched this long.",
            "who": "you",
            "was": "Max elapsed minutes",
            "ids": [
                "SET-138"
            ]
        },
        "playback.lookup-shows": {
            "group": "playback",
            "section": "finding-intros-and-credits",
            "title": "Look them up for TV shows and movies",
            "help": "Uses TheIntroDB, a free online list of where intros and credits are.",
            "who": "you",
            "was": "TheIntroDB",
            "ids": [
                "SET-139"
            ]
        },
        "playback.lookup-anime": {
            "group": "playback",
            "section": "finding-intros-and-credits",
            "title": "Look them up for anime",
            "help": "Uses AniSkip, a free online list of anime openings and endings.",
            "who": "you",
            "was": "AniSkip",
            "ids": [
                "SET-140"
            ]
        },
        "privacy.status": {
            "group": "privacy",
            "section": "protection",
            "title": "Download protection",
            "help": "Shows whether downloads are going through the VPN right now. If not, it says why.",
            "who": "admin",
            "was": "Download protection / Profile / Mode / Protected apps (None) / Torrent reachability; Forwarded <PROTOCOL> port <N> is observed for torrent reachabi…",
            "ids": [
                "SET-030",
                "SET-069",
                "SET-073",
                "SET-075",
                "SET-076"
            ]
        },
        "privacy.way": {
            "group": "privacy",
            "section": "protection",
            "title": "How downloads are protected",
            "help": "The free built-in VPN hides your address from other downloaders. Torrents may be slower with it.",
            "who": "admin",
            "was": "Cloudflare WARP (default) / Existing stack / Custom VPN / Skip downloads / WARP protects privacy for managed downloader egress, but it does not pro…",
            "ids": [
                "SET-078",
                "SET-079",
                "SET-080",
                "SET-081",
                "SET-082"
            ]
        },
        "privacy.vpns": {
            "group": "privacy",
            "section": "protection",
            "title": "Your VPNs",
            "help": "Pick which of the VPNs you added to use. Downloads pause for a moment while it changes.",
            "who": "admin",
            "was": "(profile name) ((Kind)) / Switch provider",
            "ids": [
                "SET-099",
                "SET-100"
            ]
        },
        "privacy.add-vpn": {
            "group": "privacy",
            "section": "protection",
            "title": "Add your own VPN…",
            "help": "Use the settings from your VPN company. Elixir checks them before using them.",
            "who": "admin",
            "was": "Provider presets; <name>: <port forwarding> / Preset / (preset name): (forwarding label). (first note) / Type / Name / Username / Password / Forwar…",
            "ids": [
                "SET-031",
                "SET-102",
                "SET-103",
                "SET-104",
                "SET-106",
                "SET-107",
                "SET-108",
                "SET-109",
                "SET-110",
                "SET-111",
                "SET-112",
                "SET-114",
                "SET-115"
            ]
        },
        "privacy.streams": {
            "group": "privacy",
            "section": "downloads",
            "title": "Files saved from streams",
            "help": "Which of these go through the VPN.",
            "who": "admin",
            "was": "HTTP stream downloads: Auto-protect HTTP / Protect all streams / Reject HTTP / HTTP stream downloads / This applies only while acquisition material…",
            "ids": [
                "SET-013",
                "SET-084",
                "SET-085"
            ]
        },
        "privacy.language": {
            "group": "privacy",
            "section": "downloads",
            "title": "Language of downloads",
            "help": "Which spoken language to look for when Elixir picks a download.",
            "who": "admin",
            "was": "Mode: Off / Prefer / Require review; Movie English audio; Series English audio; Anime Japanese audio with English subtitles; Anime dual audio; Anim…",
            "ids": [
                "SET-012",
                "SET-172",
                "SET-173",
                "SET-174",
                "SET-175",
                "SET-176",
                "SET-177"
            ]
        },
        "privacy.speed": {
            "group": "privacy",
            "section": "download-apps",
            "title": "Download speed",
            "help": "How hard Elixir's download apps work. Faster needs a stronger computer and connection.",
            "who": "owner",
            "was": "Downloader defaults / performance profile / Balanced / Aggressive",
            "ids": []
        },
        "privacy.download-apps": {
            "group": "privacy",
            "section": "download-apps",
            "title": "How each is doing",
            "help": "Elixir's own download apps, and whether they work.",
            "who": "owner",
            "was": "Downloader health / telemetry",
            "ids": []
        },
        "sources.manage": {
            "group": "sources",
            "section": "add-ons",
            "title": "Manage add-ons…",
            "help": "Install, set up and remove add-ons.",
            "who": "owner",
            "was": "Open advanced extension settings",
            "ids": [
                "SET-123"
            ]
        },
        "sources.check": {
            "group": "sources",
            "section": "add-ons",
            "title": "Check for new add-ons",
            "help": "Looks again for new and updated add-ons, and says when it last looked.",
            "who": "owner",
            "was": "Refresh extensions / Last refresh success: (time) / never; Last refresh error: (error) / none",
            "ids": [
                "SET-122",
                "SET-124"
            ]
        },
        "sources.list": {
            "group": "sources",
            "section": "your-sources",
            "title": "Sources",
            "help": "Each place your add-ons look for movies and shows, and whether it is working.",
            "who": "admin",
            "was": "No suite providers are installed or registered. / N release provider(s) | N stream provider(s) | N healthy / N enabled source modules / stream sour…",
            "ids": [
                "SET-014",
                "SET-015",
                "SET-178",
                "SET-179",
                "SET-180"
            ]
        },
        "sources.movies": {
            "group": "sources",
            "section": "where-new-titles-come-from",
            "title": "Movies",
            "help": "Which add-on finds and adds new movies.",
            "who": "admin",
            "was": "Movie / Series / Anime (choices: Auto-select / Elixir Extension Suite / <manager name>) / Movie",
            "ids": [
                "SET-011",
                "SET-126"
            ]
        },
        "sources.series": {
            "group": "sources",
            "section": "where-new-titles-come-from",
            "title": "TV shows",
            "help": "Which add-on finds and adds new TV shows.",
            "who": "admin",
            "was": "Series",
            "ids": [
                "SET-127"
            ]
        },
        "sources.anime": {
            "group": "sources",
            "section": "where-new-titles-come-from",
            "title": "Anime",
            "help": "Which add-on finds and adds new anime.",
            "who": "admin",
            "was": "Anime",
            "ids": [
                "SET-128"
            ]
        },
        "sources.store": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Add-on store connection",
            "help": "Whether the add-on store is connected right now, and what it is doing.",
            "who": "owner",
            "was": "",
            "ids": [
                "SET-053"
            ]
        },
        "sources.store-vpn": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Connect the store safely",
            "help": "Cloudflare's free VPN, only for the add-on store. Your downloads keep their own.",
            "who": "owner",
            "was": "Free marketplace VPN / Enable free marketplace VPN / Disconnect marketplace VPN / Cloudflare terms / Cloudflare privacy",
            "ids": []
        },
        "sources.store-help": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Help run the store for others",
            "help": "Your server shares add-ons with other servers when your internet allows it.",
            "who": "owner",
            "was": "Help power the extension marketplace / I understand the contribution limits and risks",
            "ids": []
        },
        "sources.store-limit": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Your internet has a data limit",
            "help": "With a limit, or if you are not sure, your server never helps by itself.",
            "who": "owner",
            "was": "Connection data plan / Unmetered / Metered",
            "ids": []
        },
        "sources.store-paid": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Optional paid support",
            "help": "Records whether you would like optional paid support. Paid accounts are not active here yet. To turn it on you confirm that Elixir would see which account asks, and for which add-on.",
            "who": "owner",
            "was": "Record my preference for optional public paid support",
            "ids": []
        },
        "sources.store-file": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Your own VPN file",
            "help": "For the add-on store only, used when your server is set up for your own file. Kept hidden on your server.",
            "who": "owner",
            "was": "Custom marketplace VPN connection / WireGuard",
            "ids": []
        },
        "sources.store-details": {
            "group": "sources",
            "section": "the-add-on-store",
            "title": "Details for fixing problems",
            "help": "What the add-on store is doing on the server right now.",
            "who": "owner",
            "was": "Retry connection / applied roles / catalog refresh",
            "ids": []
        },
        "people.sign-out": {
            "group": "people",
            "section": "signing-in",
            "title": "Sign out of this server",
            "help": "This computer forgets your sign-in. You will need to sign in again.",
            "who": "you",
            "was": "Clear auth",
            "ids": [
                "SET-201"
            ]
        },
        "people.online": {
            "group": "people",
            "section": "signing-in",
            "title": "Online account",
            "help": "The account that finds your servers when you are away from home.",
            "who": "you",
            "was": "Control plane authenticated | Control plane not signed in",
            "ids": [
                "SET-051"
            ]
        },
        "people.online-sign-out": {
            "group": "people",
            "section": "signing-in",
            "title": "Sign out of your online account",
            "help": "You stay signed in to this server.",
            "who": "you",
            "was": "Clear control plane auth",
            "ids": [
                "SET-202"
            ]
        },
        "server.address": {
            "group": "server",
            "section": "connection",
            "title": "Server address",
            "help": "Where this app finds your server. Changing it switches servers; you may need to sign in again.",
            "who": "you",
            "was": "placeholder: http://192.168.1.10:44301",
            "ids": [
                "SET-046"
            ]
        },
        "server.reach": {
            "group": "server",
            "section": "connection",
            "title": "How to reach the server",
            "help": "Automatic works at home and away.",
            "who": "you",
            "was": "Network profile; options: auto, lan, wan",
            "ids": [
                "SET-048"
            ]
        },
        "server.home": {
            "group": "server",
            "section": "other-servers",
            "title": "Servers at home",
            "help": "Elixir servers this computer can see on your home network.",
            "who": "you",
            "was": "Refresh LAN / Probe / Local servers / No endpoint | Use / Use / No local servers yet.",
            "ids": [
                "SET-056",
                "SET-058",
                "SET-059",
                "SET-060",
                "SET-061",
                "SET-062",
                "SET-067"
            ]
        },
        "server.account": {
            "group": "server",
            "section": "other-servers",
            "title": "Servers on your online account",
            "help": "Servers saved to your online account, even ones away from home.",
            "who": "you",
            "was": "Refresh registry / Registry servers / Sign in to the control plane to load registry servers. / Use / No registry servers yet.",
            "ids": [
                "SET-057",
                "SET-063",
                "SET-064",
                "SET-065",
                "SET-066"
            ]
        },
        "server.graphics": {
            "group": "server",
            "section": "what-this-server-can-do",
            "title": "Graphics card",
            "help": "Whether the server can use its graphics card to keep playback smooth.",
            "who": "admin",
            "was": "Checking server hardware acceleration. / Hardware acceleration is disabled on this server. / Hardware readiness has not completed yet. … / <first w…",
            "ids": [
                "SET-018",
                "SET-019",
                "SET-187",
                "SET-188"
            ]
        },
        "server.anime": {
            "group": "server",
            "section": "what-this-server-can-do",
            "title": "Smarter anime matching",
            "help": "Whether this server uses its own AI to pick the right anime episodes.",
            "who": "admin",
            "was": "Refresh / Checking local anime matching hardware… / Local AI is enabled. … / This server did not qualify for automatic local AI. Deterministic anim…",
            "ids": [
                "SET-005",
                "SET-006",
                "SET-182",
                "SET-183",
                "SET-185"
            ]
        },
        "server.anime-anyway": {
            "group": "server",
            "section": "what-this-server-can-do",
            "title": "Use it anyway",
            "help": "Better anime matches on this slower server, but downloads take longer.",
            "who": "admin",
            "was": "Allow local AI on slower hardware",
            "ids": [
                "SET-039",
                "SET-184"
            ]
        },
        "server.live-setup": {
            "group": "server",
            "section": "live-tv",
            "title": "Set up Live TV…",
            "help": "Where Live TV comes from, who can watch it and who is watching.",
            "who": "live-setup",
            "was": "Open Live administration",
            "ids": [
                "SET-120"
            ]
        },
        "server.live-protect": {
            "group": "server",
            "section": "live-tv",
            "title": "Protect Live TV",
            "help": "Whether this server fetches Live TV through the VPN.",
            "who": "live-owner",
            "was": "Live stream egress",
            "ids": [
                "SET-052"
            ]
        },
        "advanced.checks": {
            "group": "advanced",
            "section": "vpn-check-up",
            "title": "Protection checks",
            "help": "The results of Elixir's checks that downloads are really protected.",
            "who": "admin",
            "was": "Diagnostics / (Status) (detail, else code) / WARP (Status) / (detail, else code)",
            "ids": [
                "SET-116",
                "SET-117"
            ]
        },
        "advanced.changes": {
            "group": "advanced",
            "section": "vpn-check-up",
            "title": "Recent VPN changes",
            "help": "The last few changes and whether they worked.",
            "who": "admin",
            "was": "(Operation): (Status)",
            "ids": [
                "SET-118"
            ]
        },
        "advanced.repair": {
            "group": "advanced",
            "section": "vpn-check-up",
            "title": "Repair the built-in VPN",
            "help": "Resets the built-in VPN and switches back to it. Until it is back, it protects nothing.",
            "who": "admin",
            "was": "Reset WARP",
            "ids": [
                "SET-113"
            ]
        },
        "advanced.port": {
            "group": "advanced",
            "section": "vpn-check-up",
            "title": "VPN port for faster torrents",
            "help": "The port you entered when you added your VPN, if any.",
            "who": "admin",
            "was": "Forwarded <PROTOCOL> port <port> is observed for torrent reachability. / qBittorrent listen-port sync target: <port>. <detail>",
            "ids": [
                "SET-070",
                "SET-071"
            ]
        },
        "advanced.port-match": {
            "group": "advanced",
            "section": "vpn-check-up",
            "title": "Match Elixir's downloader to it",
            "help": "Sets Elixir's torrent downloader to use that port.",
            "who": "admin",
            "was": "Sync qB listen port",
            "ids": [
                "SET-072"
            ]
        },
        "advanced.routes": {
            "group": "advanced",
            "section": "where-each-download-goes",
            "title": "Download app and folder for each kind",
            "help": "For torrents, Usenet, debrid and streams, and for each add-on.",
            "who": "admin",
            "was": "<Owner> <Role>: <Binding>[ inherited][ selected] / <Provider kind> via <extension id> / Category <category> -> <path> / Protected local / External…",
            "ids": [
                "SET-087",
                "SET-088",
                "SET-089",
                "SET-090",
                "SET-091",
                "SET-092",
                "SET-093",
                "SET-094",
                "SET-097"
            ]
        },
        "advanced.default-app": {
            "group": "advanced",
            "section": "where-each-download-goes",
            "title": "Default app for torrents and Usenet",
            "help": "Normally follows How downloads are protected. Change it only if you were told to.",
            "who": "admin",
            "was": "Protected local / External stack",
            "ids": [
                "SET-095",
                "SET-096"
            ]
        },
        "advanced.playing": {
            "group": "advanced",
            "section": "playing-now",
            "title": "Your videos playing now",
            "help": "Each video you are playing, or that failed, to help fix playback problems.",
            "who": "you",
            "was": "Refresh / tracks v:<video> a:<audio> s:<subtitle> / speed N.NNx / software or <hardware api> / bandwidth N Mbps / Last error: <text> or none / Play…",
            "ids": [
                "SET-020",
                "SET-029",
                "SET-189",
                "SET-190",
                "SET-191",
                "SET-192"
            ]
        },
        "advanced.graphics-check": {
            "group": "advanced",
            "section": "graphics-card",
            "title": "Graphics card check",
            "help": "Each graphics card the server tested, with advice such as updating its driver.",
            "who": "admin",
            "was": "<api> | <gpu model>; status word; api: / vendor: / driver: pills; advice message",
            "ids": [
                "SET-017"
            ]
        },
        "advanced.online-address": {
            "group": "advanced",
            "section": "this-app",
            "title": "Online account address",
            "help": "Only change this if you were told to.",
            "who": "you",
            "was": "Control plane URL; placeholder: https://control.elixir.media",
            "ids": [
                "SET-050"
            ]
        },
        "advanced.formats": {
            "group": "advanced",
            "section": "this-app",
            "title": "What this computer can play",
            "help": "The file and sound formats the app tells the server it can play.",
            "who": "you",
            "was": "Supported containers / Supported video codecs / Supported audio codecs",
            "ids": [
                "SET-008",
                "SET-198",
                "SET-199",
                "SET-200"
            ]
        }
    })

    function row(name) {
        return rows[name] || ({ group: "", section: "", title: "", help: "", who: "nobody", was: "", ids: [] })
    }

    function group(id) {
        for (var i = 0; i < groups.length; ++i) {
            if (groups[i].id === id) {
                return groups[i]
            }
        }
        return null
    }
}
