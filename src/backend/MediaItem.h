#pragma once

#include <QString>
#include <QStringList>

struct MediaItem {
    QString id;
    QString title;
    QString type;
    int year = 0;
    QString updatedAt;
    int runtimeSeconds = 0;
    QString lastPlayedAt;
    QString posterUrl;
    QString backdropUrl;
    QString overview;
    QStringList genres;
    double progress = 0.0;
    // How far into the title playback stopped and how long it is, in seconds. For a series
    // these are the episode it stopped in. Both are 0 when nothing is in progress.
    int resumeSeconds = 0;
    int durationSeconds = 0;
    // For a series in progress: the episode playback stopped in, and its season, by id. The
    // library list says no more about the episode than that. Empty for a film and when nothing
    // is in progress.
    QString resumeEpisodeId;
    QString resumeSeasonId;
    bool trackedByManager = false;
    bool canStopTracking = false;
    QString managerLabel;
};
