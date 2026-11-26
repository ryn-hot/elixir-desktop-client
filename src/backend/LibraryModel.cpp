#include "backend/LibraryModel.h"

#include "backend/KeyedDiff.h"

#include <QJsonValue>
#include <QMetaType>
#include <QQmlEngine>
#include <QUrl>

#include <algorithm>

namespace {

// The roles whose values differ between two versions of the same item.
QList<int> changedRoles(const MediaItem &before, const MediaItem &after) {
    QList<int> roles;
    if (before.title != after.title) roles.append(MediaRoles::TitleRole);
    if (before.type != after.type) roles.append(MediaRoles::TypeRole);
    if (before.year != after.year) roles.append(MediaRoles::YearRole);
    if (before.posterUrl != after.posterUrl) roles.append(MediaRoles::PosterRole);
    if (before.backdropUrl != after.backdropUrl) roles.append(MediaRoles::BackdropRole);
    if (before.overview != after.overview) roles.append(MediaRoles::OverviewRole);
    if (before.genres != after.genres) roles.append(MediaRoles::GenresRole);
    if (before.progress != after.progress) roles.append(MediaRoles::ProgressRole);
    if (before.runtimeSeconds != after.runtimeSeconds) roles.append(MediaRoles::RuntimeRole);
    if (before.lastPlayedAt != after.lastPlayedAt) roles.append(MediaRoles::LastPlayedAtRole);
    if (before.updatedAt != after.updatedAt) roles.append(MediaRoles::UpdatedAtRole);
    if (before.trackedByManager != after.trackedByManager) roles.append(MediaRoles::TrackedByManagerRole);
    if (before.canStopTracking != after.canStopTracking) roles.append(MediaRoles::CanStopTrackingRole);
    if (before.managerLabel != after.managerLabel) roles.append(MediaRoles::ManagerLabelRole);
    if (before.resumeSeconds != after.resumeSeconds) roles.append(MediaRoles::ResumeSecondsRole);
    if (before.durationSeconds != after.durationSeconds) roles.append(MediaRoles::DurationSecondsRole);
    if (before.resumeEpisodeId != after.resumeEpisodeId) roles.append(MediaRoles::ResumeEpisodeIdRole);
    if (before.resumeSeasonId != after.resumeSeasonId) roles.append(MediaRoles::ResumeSeasonIdRole);
    return roles;
}

}  // namespace

MediaFilterModel::MediaFilterModel(QObject *parent)
    : QSortFilterProxyModel(parent) {
    setDynamicSortFilter(true);
    setSortCaseSensitivity(Qt::CaseInsensitive);
    setSortLocaleAware(true);

    auto emitCountChanged = [this]() { emit countChanged(); };
    connect(this, &QAbstractItemModel::rowsInserted, this, emitCountChanged);
    connect(this, &QAbstractItemModel::rowsRemoved, this, emitCountChanged);
    connect(this, &QAbstractItemModel::modelReset, this, emitCountChanged);
    connect(this, &QAbstractItemModel::layoutChanged, this, emitCountChanged);
}

QString MediaFilterModel::typeFilter() const {
    return m_typeFilter;
}

void MediaFilterModel::setTypeFilter(const QString &value) {
    if (m_typeFilter == value) {
        return;
    }
    m_typeFilter = value;
    invalidateFilter();
    emit typeFilterChanged();
}

QString MediaFilterModel::searchQuery() const {
    return m_searchQuery;
}

void MediaFilterModel::setSearchQuery(const QString &value) {
    if (m_searchQuery == value) {
        return;
    }
    m_searchQuery = value;
    invalidateFilter();
    emit searchQueryChanged();
}

bool MediaFilterModel::requireProgress() const {
    return m_requireProgress;
}

void MediaFilterModel::setRequireProgress(bool value) {
    if (m_requireProgress == value) {
        return;
    }
    m_requireProgress = value;
    invalidateFilter();
    emit requireProgressChanged();
}

int MediaFilterModel::count() const {
    return rowCount();
}

bool MediaFilterModel::filterAcceptsRow(int sourceRow, const QModelIndex &sourceParent) const {
    const QModelIndex index = sourceModel()->index(sourceRow, 0, sourceParent);
    if (!m_typeFilter.isEmpty()) {
        const QString type = sourceModel()->data(index, MediaRoles::TypeRole).toString();
        if (type != m_typeFilter) {
            return false;
        }
    }
    if (!m_searchQuery.trimmed().isEmpty()) {
        const QString query = m_searchQuery.trimmed();
        const QString title = sourceModel()->data(index, MediaRoles::TitleRole).toString();
        const QString overview = sourceModel()->data(index, MediaRoles::OverviewRole).toString();
        if (!title.contains(query, Qt::CaseInsensitive) &&
            !overview.contains(query, Qt::CaseInsensitive)) {
            return false;
        }
    }
    if (m_requireProgress) {
        const double progress = sourceModel()->data(index, MediaRoles::ProgressRole).toDouble();
        if (progress <= 0.0) {
            return false;
        }
    }
    return true;
}

// Items that compare equal (the same update time, year or title) keep the order the server sent
// them in. Sorting everything at once already gives that order; saying it here makes a row that
// is put in or changed on its own land in the same place, so a shelf shows one order however it
// got there.
bool MediaFilterModel::lessThan(const QModelIndex &sourceLeft, const QModelIndex &sourceRight) const {
    if (QSortFilterProxyModel::lessThan(sourceLeft, sourceRight)) {
        return true;
    }
    if (QSortFilterProxyModel::lessThan(sourceRight, sourceLeft)) {
        return false;
    }
    // For a descending sort Qt asks the question with the two rows swapped.
    return sortOrder() == Qt::AscendingOrder ? sourceLeft.row() < sourceRight.row()
                                             : sourceLeft.row() > sourceRight.row();
}

bool MediaFilterModel::isOutOfOrder(int sourceRow) const {
    const QModelIndex source = sourceModel()->index(sourceRow, 0);
    const QModelIndex shown = mapFromSource(source);
    if (!shown.isValid() || !filterAcceptsRow(sourceRow, QModelIndex())) {
        // Not shown here, or about to leave: its place here does not matter.
        return false;
    }
    const auto sortsBefore = [this](const QModelIndex &first, const QModelIndex &second) {
        return sortOrder() == Qt::AscendingOrder ? lessThan(first, second) : lessThan(second, first);
    };
    if (shown.row() > 0 && sortsBefore(source, mapToSource(index(shown.row() - 1, 0)))) {
        return true;
    }
    return shown.row() + 1 < rowCount() && sortsBefore(mapToSource(index(shown.row() + 1, 0)), source);
}

LibraryModel::LibraryModel(QObject *parent)
    : QAbstractListModel(parent) {
    for (MediaFilterModel *model : {&m_allModel, &m_moviesModel, &m_seriesModel, &m_animeModel, &m_continueModel, &m_searchModel}) {
        QQmlEngine::setObjectOwnership(model, QQmlEngine::CppOwnership);
    }

    m_allModel.setSourceModel(this);

    m_moviesModel.setSourceModel(this);
    m_moviesModel.setTypeFilter("movie");

    m_seriesModel.setSourceModel(this);
    m_seriesModel.setTypeFilter("series");

    m_animeModel.setSourceModel(this);
    m_animeModel.setTypeFilter("anime");

    m_continueModel.setSourceModel(this);
    m_continueModel.setRequireProgress(true);

    m_searchModel.setSourceModel(this);
    applySortMode();
    applyFilterMode();
}

int LibraryModel::rowCount(const QModelIndex &parent) const {
    if (parent.isValid()) {
        return 0;
    }
    return m_items.size();
}

QVariant LibraryModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.row() < 0 || index.row() >= m_items.size()) {
        return QVariant();
    }
    const MediaItem &item = m_items.at(index.row());
    switch (role) {
        case MediaRoles::IdRole:
            return item.id;
        case MediaRoles::TitleRole:
            return item.title;
        case MediaRoles::TypeRole:
            return item.type;
        case MediaRoles::YearRole:
            return item.year;
        case MediaRoles::PosterRole:
            return item.posterUrl;
        case MediaRoles::BackdropRole:
            return item.backdropUrl;
        case MediaRoles::OverviewRole:
            return item.overview;
        case MediaRoles::GenresRole:
            return item.genres;
        case MediaRoles::ProgressRole:
            return item.progress;
        case MediaRoles::RuntimeRole:
            return item.runtimeSeconds;
        case MediaRoles::LastPlayedAtRole:
            return item.lastPlayedAt;
        case MediaRoles::UpdatedAtRole:
            return item.updatedAt;
        case MediaRoles::TrackedByManagerRole:
            return item.trackedByManager;
        case MediaRoles::CanStopTrackingRole:
            return item.canStopTracking;
        case MediaRoles::ManagerLabelRole:
            return item.managerLabel;
        case MediaRoles::ResumeSecondsRole:
            return item.resumeSeconds;
        case MediaRoles::DurationSecondsRole:
            return item.durationSeconds;
        case MediaRoles::ResumeEpisodeIdRole:
            return item.resumeEpisodeId;
        case MediaRoles::ResumeSeasonIdRole:
            return item.resumeSeasonId;
        default:
            return QVariant();
    }
}

QHash<int, QByteArray> LibraryModel::roleNames() const {
    return {
        {MediaRoles::IdRole, "mediaId"},
        {MediaRoles::TitleRole, "title"},
        {MediaRoles::TypeRole, "type"},
        {MediaRoles::YearRole, "year"},
        {MediaRoles::PosterRole, "poster"},
        {MediaRoles::BackdropRole, "backdrop"},
        {MediaRoles::OverviewRole, "overview"},
        {MediaRoles::GenresRole, "genres"},
        {MediaRoles::ProgressRole, "progress"},
        {MediaRoles::RuntimeRole, "runtime"},
        {MediaRoles::LastPlayedAtRole, "lastPlayedAt"},
        {MediaRoles::UpdatedAtRole, "updatedAt"},
        {MediaRoles::TrackedByManagerRole, "trackedByManager"},
        {MediaRoles::CanStopTrackingRole, "canStopTracking"},
        {MediaRoles::ManagerLabelRole, "managerLabel"},
        {MediaRoles::ResumeSecondsRole, "resumeSeconds"},
        {MediaRoles::DurationSecondsRole, "durationSeconds"},
        {MediaRoles::ResumeEpisodeIdRole, "resumeEpisodeId"},
        {MediaRoles::ResumeSeasonIdRole, "resumeSeasonId"},
    };
}

int LibraryModel::count() const {
    return m_items.size();
}

QVariantMap LibraryModel::get(int index) const {
    if (index < 0 || index >= m_items.size()) {
        return QVariantMap();
    }
    const MediaItem &item = m_items.at(index);
    return {
        {"mediaId", item.id},
        {"title", item.title},
        {"type", item.type},
        {"year", item.year},
        {"poster", item.posterUrl},
        {"backdrop", item.backdropUrl},
        {"overview", item.overview},
        {"genres", item.genres},
        {"progress", item.progress},
        {"runtime", item.runtimeSeconds},
        {"lastPlayedAt", item.lastPlayedAt},
        {"updatedAt", item.updatedAt},
        {"trackedByManager", item.trackedByManager},
        {"canStopTracking", item.canStopTracking},
        {"managerLabel", item.managerLabel},
        {"resumeSeconds", item.resumeSeconds},
        {"durationSeconds", item.durationSeconds},
        {"resumeEpisodeId", item.resumeEpisodeId},
        {"resumeSeasonId", item.resumeSeasonId},
    };
}

int LibraryModel::indexOfId(const QString &id) const {
    for (int i = 0; i < m_items.size(); ++i) {
        if (m_items.at(i).id == id) {
            return i;
        }
    }
    return -1;
}

QAbstractItemModel *LibraryModel::allModel() {
    return &m_allModel;
}

QAbstractItemModel *LibraryModel::moviesModel() {
    return &m_moviesModel;
}

QAbstractItemModel *LibraryModel::seriesModel() {
    return &m_seriesModel;
}

QAbstractItemModel *LibraryModel::animeModel() {
    return &m_animeModel;
}

QAbstractItemModel *LibraryModel::continueWatchingModel() {
    return &m_continueModel;
}

QAbstractItemModel *LibraryModel::searchModel() {
    return &m_searchModel;
}

QString LibraryModel::searchQuery() const {
    return m_searchQuery;
}

void LibraryModel::setSearchQuery(const QString &value) {
    if (m_searchQuery == value) {
        return;
    }
    m_searchQuery = value;
    applySearchQuery();
    emit searchQueryChanged();
}

QString LibraryModel::baseUrl() const {
    return m_baseUrl;
}

void LibraryModel::setBaseUrl(const QString &value) {
    const QString trimmed = value.trimmed();
    if (m_baseUrl == trimmed) {
        return;
    }
    m_baseUrl = trimmed;
    emit baseUrlChanged();
}

QString LibraryModel::sortMode() const {
    return m_sortMode;
}

void LibraryModel::setSortMode(const QString &value) {
    const QString normalized = value.trimmed().isEmpty() ? "recent" : value.trimmed().toLower();
    if (m_sortMode == normalized) {
        return;
    }
    m_sortMode = normalized;
    applySortMode();
    emit sortModeChanged();
}

QString LibraryModel::filterMode() const {
    return m_filterMode;
}

void LibraryModel::setFilterMode(const QString &value) {
    const QString normalized = value.trimmed().isEmpty() ? "all" : value.trimmed().toLower();
    if (m_filterMode == normalized) {
        return;
    }
    m_filterMode = normalized;
    applyFilterMode();
    emit filterModeChanged();
}

// Takes the server's list and ends with exactly the rows, in exactly the order, that replacing
// everything would give. It gets there by row: items that left are removed, new ones are put in,
// and an item that is still there keeps its row and is told which of its values changed. So a
// shelf keeps its cards and its place when the library is fetched again.
//
// An item that changed place in the server's order is taken out and put back, never moved. The
// shelves read this model through sorting proxies, and a proxy answers a move in its source with
// a layout change that views treat as a reset.
//
// The same is done for an item whose new values change its place on a shelf (watched again, so
// first in Continue Watching). Told only "this row changed", a proxy re-sorts with a layout
// change; a view keeps its cards through that but hands them different items, so every card
// between the old and the new place swaps its picture. Taken out and put back, only that one
// item's card is made again and the others keep what they show.
//
// Should a handler hand in another list while this one is still being taken in, that list waits
// and is taken in next; only the newest one waiting is kept.
void LibraryModel::setItems(const QVariantList &items) {
    if (m_applying) {
        m_waitingList = items;
        m_listWaiting = true;
        return;
    }
    m_applying = true;
    applyItems(items);
    while (m_listWaiting) {
        const QVariantList waiting = m_waitingList;
        m_listWaiting = false;
        m_waitingList.clear();
        applyItems(waiting);
    }
    m_applying = false;
}

void LibraryModel::applyItems(const QVariantList &items) {
    QVector<MediaItem> next;
    next.reserve(items.size());
    for (const QVariant &value : items) {
        const QVariantMap map = value.toMap();
        if (!map.isEmpty()) {
            next.push_back(itemFromVariant(map));
        }
    }

    QStringList before;
    before.reserve(m_items.size());
    for (const MediaItem &item : std::as_const(m_items)) {
        before.append(item.id);
    }
    QStringList after;
    after.reserve(next.size());
    for (const MediaItem &item : std::as_const(next)) {
        after.append(item.id);
    }

    const KeyedDiff::Plan plan = KeyedDiff::plan(before, after, KeyedDiff::Reorder::RemoveAndInsert);
    if (plan.reset) {
        // Nothing to keep: the first list, an emptied library, another server, or ids that
        // cannot tell items apart.
        beginResetModel();
        m_items = next;
        endResetModel();
        emit countChanged();
        return;
    }

    for (const KeyedDiff::Op &op : plan.ops) {
        if (op.kind == KeyedDiff::Op::Remove) {
            beginRemoveRows(QModelIndex(), op.first, op.last);
            m_items.remove(op.first, op.last - op.first + 1);
            endRemoveRows();
        } else if (op.kind == KeyedDiff::Op::Insert) {
            beginInsertRows(QModelIndex(), op.first, op.last);
            for (int row = op.first; row <= op.last; ++row) {
                m_items.insert(row, next.at(row));
            }
            endInsertRows();
        }
    }

    // Every row is now in its final place. Each kept row whose values changed is handled on its
    // own, so the shelves are in step with the model before the next row is looked at.
    for (int row = 0; row < next.size(); ++row) {
        if (plan.fresh.at(row)) {
            continue;
        }
        const QList<int> roles = changedRoles(m_items.at(row), next.at(row));
        if (roles.isEmpty()) {
            continue;
        }
        m_items[row] = next.at(row);
        if (!outOfOrderOnAnyShelf(row)) {
            emit dataChanged(index(row), index(row), roles);
            continue;
        }
        const MediaItem item = m_items.at(row);
        beginRemoveRows(QModelIndex(), row, row);
        m_items.removeAt(row);
        endRemoveRows();
        beginInsertRows(QModelIndex(), row, row);
        m_items.insert(row, item);
        endInsertRows();
    }

    // Sent after every list, as before: Home reads its first item again when this fires.
    emit countChanged();
}

MediaItem LibraryModel::itemFromVariant(const QVariantMap &map) const {
    MediaItem item;
    item.id = map.value("id").toString();
    item.title = map.value("title").toString();
    item.type = map.value("type").toString();
    item.year = map.value("year").toInt();
    item.updatedAt = map.value("updated_at").toString();
    item.runtimeSeconds = map.value("runtime_seconds").toInt();
    item.progress = map.value("progress").toDouble();
    const QVariantMap playbackState = map.value("playback_state").toMap();
    if (!playbackState.isEmpty()) {
        const double resumeSeconds = playbackState.value(
                                                "resume_seconds",
                                                playbackState.value("resumeSeconds"))
                                                .toDouble();
        const double durationSeconds = playbackState.value(
                                                  "duration_seconds",
                                                  playbackState.value("durationSeconds"))
                                                  .toDouble();
        const bool watched = playbackState.value("watched").toBool();
        if (!watched && resumeSeconds > 0.0 && durationSeconds > 0.0) {
            // Kept as they came, so a screen can say how much is left. For a series the
            // server reports the episode playback stopped in.
            item.resumeSeconds = int(resumeSeconds);
            item.durationSeconds = int(durationSeconds);
            // For a series the state is an episode's: keep which one, and its season.
            if (playbackState.value("item_type", playbackState.value("itemType")).toString() == QLatin1String("episode")) {
                item.resumeEpisodeId = playbackState.value("item_id", playbackState.value("itemId")).toString();
                item.resumeSeasonId = playbackState.value("season_id", playbackState.value("seasonId")).toString();
            }
            if (item.progress <= 0.0) {
                item.progress = std::min(0.98, std::max(0.0, resumeSeconds / durationSeconds));
            }
        }
    }
    item.lastPlayedAt = playbackState.value(
                                      "last_played_at",
                                      playbackState.value("lastPlayedAt"))
                                      .toString();
    const QVariantMap lifecycle = map.value("lifecycle").toMap();
    item.trackedByManager = lifecycle.value(
                                  "trackedByManager",
                                  lifecycle.value("tracked_by_manager"))
                                  .toBool();
    item.canStopTracking = lifecycle.value(
                               "canStopTracking",
                               lifecycle.value("can_stop_tracking"))
                               .toBool();
    item.managerLabel = lifecycle.value(
                            "managerLabel",
                            lifecycle.value("manager_label"))
                            .toString();

    const QVariantMap metadata = map.value("metadata").toMap();
    item.posterUrl = resolveUrl(map.value("poster_url").toString());
    item.backdropUrl = resolveUrl(map.value("backdrop_url").toString());
    const QString bannerUrl = resolveUrl(map.value("banner_url").toString());
    if (item.title.trimmed().isEmpty()) {
        item.title = extractTitle(metadata);
    }
    if (item.year <= 0) {
        item.year = extractYear(metadata);
    }
    if (item.posterUrl.isEmpty()) {
        item.posterUrl = resolveUrl(extractImage(metadata, {"poster", "posterUrl", "poster_url", "poster_path", "cover", "image"}));
    }
    if (item.backdropUrl.isEmpty()) {
        item.backdropUrl = resolveUrl(extractImage(metadata, {"background", "backdrop", "fanart", "backdropUrl", "backdrop_path"}));
    }
    if (item.backdropUrl.isEmpty() && !bannerUrl.isEmpty()) {
        item.backdropUrl = bannerUrl;
    }
    if (item.backdropUrl.isEmpty()) {
        item.backdropUrl = item.posterUrl;
    }
    item.overview = extractDescription(metadata);
    if (item.overview.isEmpty()) {
        item.overview = map.value("description").toString();
        if (item.overview.isEmpty()) {
            item.overview = map.value("summary").toString();
        }
    }
    item.genres = extractGenres(map, metadata);

    return item;
}

QString LibraryModel::resolveUrl(const QString &value) const {
    const QString trimmed = value.trimmed();
    if (trimmed.isEmpty()) {
        return QString();
    }
    const QUrl url(trimmed);
    if (!url.isRelative() || m_baseUrl.trimmed().isEmpty()) {
        return trimmed;
    }
    const QUrl base(m_baseUrl);
    if (!base.isValid()) {
        return trimmed;
    }
    return base.resolved(QUrl(trimmed)).toString();
}

QString LibraryModel::extractImage(const QVariantMap &metadata, const QStringList &keys) const {
    for (const QString &key : keys) {
        const QVariant value = metadata.value(key);
        if (!value.isValid()) {
            continue;
        }
        if (value.typeId() == QMetaType::QString) {
            const QString url = value.toString();
            if (!url.isEmpty()) {
                return url;
            }
        } else if (value.typeId() == QMetaType::QVariantMap) {
            const QVariantMap nested = value.toMap();
            const QString url = nested.value("url").toString();
            if (!url.isEmpty()) {
                return url;
            }
            for (const QString &subKey : {"extraLarge", "large", "medium", "original", "path"}) {
                const QString candidate = nested.value(subKey).toString();
                if (!candidate.isEmpty()) {
                    return candidate;
                }
            }
        }
    }

    if (metadata.contains("coverImage")) {
        const QVariantMap cover = metadata.value("coverImage").toMap();
        for (const QString &subKey : {"extraLarge", "large", "medium", "color"}) {
            const QString candidate = cover.value(subKey).toString();
            if (!candidate.isEmpty()) {
                return candidate;
            }
        }
    }

    return QString();
}

QString LibraryModel::extractDescription(const QVariantMap &metadata) const {
    for (const QString &key : {"description", "overview", "plot", "summary"}) {
        const QString raw = metadata.value(key).toString();
        if (raw.isEmpty()) {
            continue;
        }
        QString cleaned;
        cleaned.reserve(raw.size());
        bool inTag = false;
        for (const QChar &ch : raw) {
            if (ch == '<') {
                inTag = true;
                continue;
            }
            if (ch == '>') {
                inTag = false;
                continue;
            }
            if (!inTag) {
                cleaned.append(ch);
            }
        }
        return cleaned.simplified();
    }
    return QString();
}

QString LibraryModel::extractTitle(const QVariantMap &metadata) const {
    for (const QString &key : {"title", "name", "original_title", "original_name"}) {
        const QString value = metadata.value(key).toString();
        if (!value.isEmpty()) {
            return value;
        }
    }

    if (metadata.contains("title")) {
        const QVariantMap nested = metadata.value("title").toMap();
        for (const QString &key : {"english", "romaji", "native"}) {
            const QString value = nested.value(key).toString();
            if (!value.isEmpty()) {
                return value;
            }
        }
    }

    return QString();
}

int LibraryModel::extractYear(const QVariantMap &metadata) const {
    const int metaYear = metadata.value("year").toInt();
    if (metaYear > 0) {
        return metaYear;
    }

    const QString date = metadata.value("release_date").toString();
    if (date.size() >= 4) {
        const int year = date.left(4).toInt();
        if (year > 0) {
            return year;
        }
    }

    const QString firstAir = metadata.value("first_air_date").toString();
    if (firstAir.size() >= 4) {
        const int year = firstAir.left(4).toInt();
        if (year > 0) {
            return year;
        }
    }

    const QVariantMap startDate = metadata.value("startDate").toMap();
    const int startYear = startDate.value("year").toInt();
    if (startYear > 0) {
        return startYear;
    }

    return 0;
}

QStringList LibraryModel::extractGenres(const QVariantMap &map, const QVariantMap &metadata) const {
    QStringList genres;
    auto addGenre = [&genres](const QString &value) {
        const QString trimmed = value.trimmed();
        if (!trimmed.isEmpty() && !genres.contains(trimmed)) {
            genres.append(trimmed);
        }
    };

    const QVariant rawGenres = map.value("genres");
    if (rawGenres.canConvert<QVariantList>()) {
        const QVariantList list = rawGenres.toList();
        for (const QVariant &entry : list) {
            addGenre(entry.toString());
        }
    }
    if (genres.isEmpty() && rawGenres.canConvert<QStringList>()) {
        const QStringList list = rawGenres.toStringList();
        for (const QString &entry : list) {
            addGenre(entry);
        }
    }

    const QVariant metaGenres = metadata.value("genres");
    if (genres.isEmpty() && metaGenres.canConvert<QVariantList>()) {
        const QVariantList list = metaGenres.toList();
        for (const QVariant &entry : list) {
            addGenre(entry.toString());
        }
    }
    if (genres.isEmpty() && metaGenres.canConvert<QStringList>()) {
        const QStringList list = metaGenres.toStringList();
        for (const QString &entry : list) {
            addGenre(entry);
        }
    }
    if (genres.isEmpty()) {
        addGenre(metadata.value("genre").toString());
    }

    return genres;
}

bool LibraryModel::outOfOrderOnAnyShelf(int row) const {
    for (const MediaFilterModel *shelf : {&m_allModel, &m_moviesModel, &m_seriesModel, &m_animeModel, &m_continueModel, &m_searchModel}) {
        if (shelf->isOutOfOrder(row)) {
            return true;
        }
    }
    return false;
}

void LibraryModel::applySearchQuery() {
    m_searchModel.setSearchQuery(m_searchQuery);
}

void LibraryModel::applySortMode() {
    int role = MediaRoles::UpdatedAtRole;
    Qt::SortOrder order = Qt::DescendingOrder;

    if (m_sortMode == "title") {
        role = MediaRoles::TitleRole;
        order = Qt::AscendingOrder;
    } else if (m_sortMode == "year") {
        role = MediaRoles::YearRole;
        order = Qt::DescendingOrder;
    }

    for (MediaFilterModel *model : {&m_allModel, &m_moviesModel, &m_seriesModel, &m_animeModel}) {
        model->setSortRole(role);
        model->sort(0, order);
    }
    m_continueModel.setSortRole(MediaRoles::LastPlayedAtRole);
    m_continueModel.sort(0, Qt::DescendingOrder);
    m_searchModel.setSortRole(m_filterMode == "continue" ? MediaRoles::LastPlayedAtRole : role);
    m_searchModel.sort(0, m_filterMode == "continue" ? Qt::DescendingOrder : order);
}

void LibraryModel::applyFilterMode() {
    if (m_filterMode == "movies") {
        m_searchModel.setTypeFilter("movie");
        m_searchModel.setRequireProgress(false);
    } else if (m_filterMode == "series") {
        m_searchModel.setTypeFilter("series");
        m_searchModel.setRequireProgress(false);
    } else if (m_filterMode == "anime") {
        m_searchModel.setTypeFilter("anime");
        m_searchModel.setRequireProgress(false);
    } else if (m_filterMode == "continue") {
        m_searchModel.setTypeFilter(QString());
        m_searchModel.setRequireProgress(true);
    } else {
        m_searchModel.setTypeFilter(QString());
        m_searchModel.setRequireProgress(false);
    }
    applySortMode();
}
