import QtQuick
import ".."

// The Add-ons & sources group: what Elixir can find, and where it looks. Its sections are parts
// with files of their own.
SettingsPane {
    groupId: "sources"
    // Settled once the answers that add rows are in: the sources and where new titles come from
    // (one record), when Elixir last looked for new add-ons, and, for the person who runs the
    // server, the add-on store's own read, whose rows show only after it. A row wanted before
    // then is brought into sight after them, where it stays.
    settled: page === null
             || ((page.find === null || !page.find.loading)
                 && (page.sources === null || !page.sources.lookLoading)
                 && (!storePart.wanted || page.storeSettings === null
                     || (page.storeSettings.phase !== "" && page.storeSettings.phase !== "loading")))
    SourcesAddonsPart {}            // the add-ons manager, looking for new add-ons, and the list of sources
    SourcesRoutingPart {}           // which add-on finds new movies, TV shows and anime
    SourcesStorePart { id: storePart }  // the add-on store's own settings, as rows
}
