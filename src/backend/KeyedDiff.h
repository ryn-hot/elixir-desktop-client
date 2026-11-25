#pragma once

// Works out the row changes that turn one keyed list into another, so a model can tell its
// views exactly which rows came, went or moved instead of resetting. A reset makes every view
// throw its rows away and scroll back to the start.
//
// Two ways to handle a row that changed place:
//
//   Reorder::Move             the row is moved. Views that read the model directly keep the row's
//                             item on screen and slide it.
//   Reorder::RemoveAndInsert  the row is taken out and put back. Use this for a model that sits
//                             under a QSortFilterProxyModel: the proxy answers any move in its
//                             source with a layout change that carries no hint, and QML views
//                             treat that exactly like a reset.
//
// The rows that keep their place are a longest run of rows whose order is the same in both
// lists, so the fewest possible rows are moved or rebuilt.

#include <QHash>
#include <QList>
#include <QSet>
#include <QString>

#include <algorithm>

namespace KeyedDiff {

struct Op {
    enum Kind { Remove, Move, Insert };
    Kind kind;
    // Remove: the first and last row to take out, counted in the list as it is at that moment.
    // Move:   `first` is the row to move, `last` is its index once it has moved.
    // Insert: the first and last new row, counted in the finished list.
    int first;
    int last;
};

struct Plan {
    // True when the two lists cannot be matched row by row: one of them is empty, a key is empty
    // or used twice, or they share no key. The model should then replace everything.
    bool reset = false;
    // Apply in order. Removes come first, then moves, then inserts.
    QList<Op> ops;
    // One entry per row of the finished list. True for a row that is new to the views (put in by
    // an Insert). False for a row that was there before; its contents may still have changed.
    QList<bool> fresh;
};

enum class Reorder { Move, RemoveAndInsert };

// True when every key is non-empty and used once.
inline bool usableKeys(const QList<QString> &keys) {
    QSet<QString> seen;
    seen.reserve(keys.size());
    for (const QString &key : keys) {
        if (key.isEmpty() || seen.contains(key)) {
            return false;
        }
        seen.insert(key);
    }
    return true;
}

// The positions, within `values`, of a longest strictly increasing run. `values` must not repeat.
inline QList<int> longestIncreasingRun(const QList<int> &values) {
    QList<int> tails;  // tails[k]: where the smallest last value of a run of length k + 1 sits
    QList<int> previous(values.size(), -1);
    for (int i = 0; i < values.size(); ++i) {
        const auto spot = std::lower_bound(
            tails.begin(), tails.end(), values.at(i),
            [&values](int tail, int value) { return values.at(tail) < value; });
        if (spot != tails.begin()) {
            previous[i] = *(spot - 1);
        }
        if (spot == tails.end()) {
            tails.append(i);
        } else {
            *spot = i;
        }
    }
    QList<int> run;
    for (int i = tails.isEmpty() ? -1 : tails.constLast(); i >= 0; i = previous.at(i)) {
        run.prepend(i);
    }
    return run;
}

namespace detail {

// Appends Remove ops for the rows marked true, last run first so earlier rows keep their index.
inline void appendRemoves(const QList<bool> &leaving, QList<Op> &ops) {
    int row = leaving.size() - 1;
    while (row >= 0) {
        if (!leaving.at(row)) {
            --row;
            continue;
        }
        const int last = row;
        while (row > 0 && leaving.at(row - 1)) {
            --row;
        }
        ops.append({Op::Remove, row, last});
        --row;
    }
}

// Appends Insert ops for the rows marked true, first run first, in the finished list's positions.
inline void appendInserts(const QList<bool> &arriving, QList<Op> &ops) {
    int row = 0;
    while (row < arriving.size()) {
        if (!arriving.at(row)) {
            ++row;
            continue;
        }
        const int first = row;
        while (row + 1 < arriving.size() && arriving.at(row + 1)) {
            ++row;
        }
        ops.append({Op::Insert, first, row});
        ++row;
    }
}

}  // namespace detail

inline Plan plan(const QList<QString> &before, const QList<QString> &after, Reorder reorder) {
    Plan result;
    if (before.isEmpty() && after.isEmpty()) {
        return result;
    }
    if (before.isEmpty() || after.isEmpty() || !usableKeys(before) || !usableKeys(after)) {
        result.reset = true;
        return result;
    }

    QHash<QString, int> placeAfter;
    placeAfter.reserve(after.size());
    for (int i = 0; i < after.size(); ++i) {
        placeAfter.insert(after.at(i), i);
    }

    // The rows that are in both lists, in their old order, each with its place in the new list.
    QList<int> stayingRows;
    QList<int> stayingPlaces;
    for (int row = 0; row < before.size(); ++row) {
        const auto found = placeAfter.constFind(before.at(row));
        if (found != placeAfter.constEnd()) {
            stayingRows.append(row);
            stayingPlaces.append(found.value());
        }
    }
    if (stayingRows.isEmpty()) {
        result.reset = true;
        return result;
    }

    // Of those, the rows that keep their place. The rest changed place.
    QList<bool> inOrder(stayingRows.size(), false);
    for (int i : longestIncreasingRun(stayingPlaces)) {
        inOrder[i] = true;
    }

    QList<bool> leaving(before.size(), true);
    QList<bool> arriving(after.size(), true);

    if (reorder == Reorder::RemoveAndInsert) {
        // Rows that changed place leave and arrive again; only rows in order stay.
        for (int i = 0; i < stayingRows.size(); ++i) {
            if (inOrder.at(i)) {
                leaving[stayingRows.at(i)] = false;
                arriving[stayingPlaces.at(i)] = false;
            }
        }
        detail::appendRemoves(leaving, result.ops);
        detail::appendInserts(arriving, result.ops);
        result.fresh = arriving;
        return result;
    }

    for (int i = 0; i < stayingRows.size(); ++i) {
        leaving[stayingRows.at(i)] = false;
        arriving[stayingPlaces.at(i)] = false;
    }
    detail::appendRemoves(leaving, result.ops);

    // What is left after the removes: the staying rows in their old order, named by their place
    // in the new list. Move each out-of-order row to just before the first settled row that
    // belongs after it. Rows not yet settled are ignored; they get their own move later.
    QList<int> current = stayingPlaces;
    QSet<int> settled;
    QList<int> movers;
    for (int i = 0; i < stayingPlaces.size(); ++i) {
        if (inOrder.at(i)) {
            settled.insert(stayingPlaces.at(i));
        } else {
            movers.append(stayingPlaces.at(i));
        }
    }
    std::sort(movers.begin(), movers.end());
    for (int mover : movers) {
        const int from = current.indexOf(mover);
        current.removeAt(from);
        int to = current.size();
        for (int i = 0; i < current.size(); ++i) {
            if (current.at(i) > mover && settled.contains(current.at(i))) {
                to = i;
                break;
            }
        }
        current.insert(to, mover);
        settled.insert(mover);
        if (from != to) {
            result.ops.append({Op::Move, from, to});
        }
    }

    detail::appendInserts(arriving, result.ops);
    result.fresh = arriving;
    return result;
}

}  // namespace KeyedDiff
