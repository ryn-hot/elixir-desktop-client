import QtQuick

// The Elixir lockup: the glass drop and the word, set as one piece.
//
//   BrandLockup { size: 24; wordAt: 28 }     sidebar header: the word starts on the label edge
//   BrandLockup { size: 48 }                 brand sheet, about box
//   BrandLockup { size: 84; stacked: true }  sign-in and splash only: the drop above the word (never under 32)
//
// `size` is the height of the drop; everything else follows from it.
//
// Side by side (the usual form)
//   word       system font, semibold, 0.75 x size (18 px beside a 24 px drop)
//   tracking   +1.2% under 24 px, none to 40 px, -0.8% above: small sizes need air, large ones do not
//   gap        0.42 x size from the edge of the bowl to the stem of the E
//   baseline   the round bowl is centred on the capitals, so it sits on the baseline like a round
//              letter, hanging below it and rising above the capitals by the same small amount;
//              the point of the drop stands clear above the word
//   The left edge of this item is the left edge of the drop itself, and its height is the
//   height of the drop, so it can be lined up with other things by eye and by number. (From
//   32 px the drop is within half a pixel of that edge, and it takes up the fraction of a pixel
//   by which the word was moved to sit on whole pixels. Under 32 px the drop is the small drop,
//   which is fitted to the pixels: it gets a whole size and a place on whole pixels, like the word.)
//
// Stacked
//   word       0.48 x size, centred under the drop: about half as wide again as the drop, so the
//              two read as one piece and the word is the foot the drop stands on
//   gap        0.23 x size from the bottom of the bowl to the top of the capitals
//   The item runs from the point of the drop to the baseline of the word (no letter in
//   "Elixir" goes below it).
Item {
    id: root
    property real size: 24
    property bool stacked: false
    property bool mono: false               // one colour: the mark takes the colour of the word
    property color color: Tokens.text       // colour of the word
    property bool glow: false               // light beneath the drop; off by default beside text
    property int weight: Font.DemiBold
    property real wordAt: -1                // side by side: x of the word, to drop it on a column; -1 = the standard gap

    readonly property int wordPx: Math.round(size * (stacked ? 0.48 : 0.75))
    readonly property real tracking: wordPx < 24 ? 0.012 : wordPx < 40 ? 0.0 : -0.008
    readonly property real gap: size * (stacked ? 0.23 : 0.42)
    readonly property real capHeight: -caps.tightBoundingRect.y
    readonly property real markWidth: mark.inkWidth
    // Side by side, the word is placed from the true width of the drop (0.711 x size), not from
    // the width the small drop was fitted to, which moves by a pixel from one screen to the next.
    // So the word, and the width of the lockup, are the same on every screen. The gap from the
    // bowl to the E is then 0.42 x size give or take a pixel: the pixel the drop was fitted by,
    // and the rounding of the word to a whole pixel.
    readonly property real wordX: stacked ? Math.round((width - word.implicitWidth + word.font.letterSpacing) / 2)
                                          : wordAt >= 0 ? wordAt : Math.round(mark.trueWidth + gap - caps.tightBoundingRect.x)
    // The word sits on whole pixels. The large mark (a vector) takes up the fraction; the small
    // mark is put on whole pixels too.
    readonly property real idealBaseline: stacked ? mark.inkHeight + gap + capHeight : mark.bowlCenterY + capHeight / 2
    readonly property real baselineY: Math.round(idealBaseline)

    implicitWidth: stacked ? Math.ceil(Math.max(mark.inkWidth, word.implicitWidth)) : Math.ceil(wordX + word.implicitWidth)
    implicitHeight: stacked ? baselineY : size
    width: implicitWidth; height: implicitHeight

    TextMetrics { id: caps; text: "E"; font: word.font }

    BrandMark {
        id: mark
        x: root.stacked ? (root.width - size) / 2 : rich ? Math.floor(inkWidth / 2) + 0.5 - centreX : -inkX
        y: rich ? root.baselineY - root.idealBaseline : Math.round((root.baselineY - root.idealBaseline) * dpr) / dpr
        size: root.size < 32 ? Math.round(root.size) : root.size
        mono: root.mono; color: root.color
        glow: root.glow
    }
    Txt {
        id: word
        x: root.wordX
        y: root.baselineY - Math.round(baselineOffset)
        text: "Elixir"
        color: root.color
        elide: Text.ElideNone
        font.pixelSize: root.wordPx
        font.weight: root.weight
        font.letterSpacing: root.wordPx * root.tracking
    }
}
