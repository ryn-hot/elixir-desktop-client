import QtQuick
import Elixir.Mpv 1.0

// The player's picture: the mpv surface alone, in a file of its own so that a test can give the
// page another surface (PlayerPage.surfaceComponent) without the mpv module.
MpvItem {
    anchors.fill: parent
    delivery: playerController.delivery
}
