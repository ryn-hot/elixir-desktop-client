import QtQuick
import Elixir.Mpv 1.0

// The Live player's picture: the mpv surface alone, filling what holds it. Nothing is bound to
// it: the Live controller sets the surface's delivery and loads the stream itself once the page
// hands it the surface. In a file of its own so that a test can give the page another surface
// (LivePlayerPage.surfaceComponent) without the mpv module.
MpvItem {
    objectName: "liveMpvSurface"
    anchors.fill: parent
}
