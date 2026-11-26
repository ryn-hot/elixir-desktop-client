import QtQuick
import ".."

// The Add-ons & sources group: what Elixir can find, and where it looks. Its sections are parts
// with files of their own.
SettingsPane {
    groupId: "sources"
    SourcesAddonsPart {}            // the add-ons manager, looking for new add-ons, and the list of sources
    SourcesRoutingPart {}           // which add-on finds new movies, TV shows and anime
    SourcesStorePart {}             // the add-on store's own connection, kept as the classic block
}
