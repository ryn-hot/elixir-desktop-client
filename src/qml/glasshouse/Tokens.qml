pragma Singleton
import QtQuick

// Glasshouse design tokens. One accent (system blue), a dark appearance, frosted chrome.
// Copied from the approved Glasshouse design.
QtObject {
    // ── Layout grid ────────────────────────────────────────────────────────────
    readonly property int windowW: 1440
    readonly property int windowH: 900
    readonly property int sidebarW: 232
    readonly property int toolbarH: 52
    readonly property int margin: 32          // content side margin
    readonly property int gutter: 16          // gap between cards
    readonly property int contentW: windowW - sidebarW - margin * 2   // 1144

    // 4-pt spacing scale
    readonly property int s1: 4
    readonly property int s2: 8
    readonly property int s3: 12
    readonly property int s4: 16
    readonly property int s5: 20
    readonly property int s6: 24
    readonly property int s8: 32
    readonly property int s10: 40

    // ── Colour roles ───────────────────────────────────────────────────────────
    readonly property color base: "#0D0E12"                    // window, behind everything
    readonly property color raised: "#1D1E24"                  // opaque fallback for glass
    readonly property color glassChrome: Qt.rgba(0.070, 0.075, 0.095, 0.56)   // sidebar / toolbar tint
    readonly property color glassPanel: Qt.rgba(0.150, 0.155, 0.185, 0.66)    // menus, toasts, dialogs

    readonly property color text: Qt.rgba(1, 1, 1, 0.95)
    readonly property color text2: Qt.rgba(1, 1, 1, 0.66)
    readonly property color text3: Qt.rgba(1, 1, 1, 0.50)
    readonly property color text4: Qt.rgba(1, 1, 1, 0.28)

    readonly property color hairline: Qt.rgba(1, 1, 1, 0.08)
    readonly property color hairlineStrong: Qt.rgba(1, 1, 1, 0.14)
    readonly property color edgeDark: Qt.rgba(0, 0, 0, 0.45)

    readonly property color fill: Qt.rgba(1, 1, 1, 0.10)        // control at rest
    readonly property color fillHover: Qt.rgba(1, 1, 1, 0.16)
    readonly property color fillPressed: Qt.rgba(0, 0, 0, 0.34)  // pushed in: a dark well, clearly below rest
    readonly property color fillSubtle: Qt.rgba(1, 1, 1, 0.06)
    readonly property color group: Qt.rgba(1, 1, 1, 0.045)      // grouped list background
    readonly property color groupBorder: Qt.rgba(1, 1, 1, 0.07)
    readonly property color well: Qt.rgba(0, 0, 0, 0.26)        // text fields, tracks

    readonly property color accent: "#0A84FF"                   // system blue, dark appearance
    readonly property color accentHover: "#379BFF"
    readonly property color accentPressed: "#0558B8"            // a clear step darker than rest
    readonly property color accentText: "#4DA5FF"               // blue used for text on dark
    readonly property color accentInk: "#8CC6FF"                // lighter blue for small text on a blue tint (status pills)
    readonly property color tealInk: "#8FDDFA"
    readonly property color accentSoft: Qt.rgba(0.04, 0.52, 1.0, 0.18)

    // Brand: the Elixir drop is a bead of blue glass. Its middle is the accent itself.
    readonly property color brand: accent                       // the brand blue = system blue
    readonly property color brandTop: "#5AB8FF"                 // top of the drop: lighter, a touch towards cyan
    readonly property color brandBottom: "#0A46C4"              // bottom of the drop: deep blue
    readonly property color brandRim: "#DDF3FF"                 // the bright edge where light catches the glass
    readonly property color brandGlow: brand                    // the light pooled beneath the drop: Elixir blue, used at about a third
    readonly property color brandInk: "#0B1F4D"                 // navy for a one-colour mark on white

    readonly property color green: "#30D158"
    readonly property color orange: "#FF9F0A"
    readonly property color red: "#FF453A"
    readonly property color redText: "#FF6B61"
    readonly property color teal: "#5AC8F5"
    readonly property color purple: "#BF7AF2"
    readonly property color indigo: "#7D7AFF"
    readonly property color grey: "#98989F"

    // ── Type scale (system font) ───────────────────────────────────────────────
    // The approved design is set in the system's own interface font. The app sets Open Sans for
    // the whole app (main.cpp), so the Glasshouse parts name the system font themselves.
    readonly property string fontFamily: Qt.platform.os === "osx" ? ".AppleSystemUIFont"
                                       : Qt.platform.os === "windows" ? "Segoe UI" : ""
    readonly property int fsHero: 46
    readonly property int fsTitle1: 34
    readonly property int fsTitle2: 22
    readonly property int fsTitle3: 17
    readonly property int fsHeadline: 15
    readonly property int fsBody: 14
    readonly property int fsControl: 13
    readonly property int fsSmall: 12
    readonly property int fsCaption: 11
    readonly property int textRender: Text.NativeRendering

    // ── Radii ─────────────────────────────────────────────────────────────────
    readonly property int rTiny: 5
    readonly property int rControl: 8
    readonly property int rCard: 10
    readonly property int rGroup: 12
    readonly property int rPanel: 16

    // ── Motion ────────────────────────────────────────────────────────────────
    readonly property int dPress: 80          // press in
    readonly property int dHover: 120         // hover in / out
    readonly property int dState: 140         // toggles, selection, busy → done
    readonly property int dPage: 280          // page change (fade + 12 px rise)
    readonly property int ease: Easing.OutCubic
    readonly property int easePage: Easing.OutQuint
}
