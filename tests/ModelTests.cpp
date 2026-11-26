// Tests for the models that keep their rows when a list is fetched again: the row-change planner
// (KeyedDiff), the general keyed model for screens (KeyedListModel) and the library model.

#include "backend/KeyedDiff.h"
#include "backend/KeyedListModel.h"
#include "backend/LibraryModel.h"

#include <QAbstractItemModelTester>
#include <QRandomGenerator>
#include <QSignalSpy>
#include <QTest>

#include <memory>

namespace {

using KeyedDiff::Op;
using KeyedDiff::Plan;
using KeyedDiff::Reorder;

// Applies a plan to a plain list, refusing anything a model could not do.
bool applyPlan(QStringList &list, const Plan &plan, const QStringList &after, QString *why) {
    int stage = 0;  // removes, then moves, then inserts
    for (const Op &op : plan.ops) {
        const int opStage = op.kind == Op::Remove ? 0 : (op.kind == Op::Move ? 1 : 2);
        if (opStage < stage) {
            *why = QStringLiteral("ops out of order");
            return false;
        }
        stage = opStage;
        if (op.kind == Op::Remove) {
            if (op.first < 0 || op.last < op.first || op.last >= list.size()) {
                *why = QStringLiteral("remove %1..%2 outside a list of %3").arg(op.first).arg(op.last).arg(list.size());
                return false;
            }
            list.remove(op.first, op.last - op.first + 1);
        } else if (op.kind == Op::Move) {
            if (op.first < 0 || op.first >= list.size() || op.last < 0 || op.last >= list.size() || op.first == op.last) {
                *why = QStringLiteral("move %1 to %2 in a list of %3").arg(op.first).arg(op.last).arg(list.size());
                return false;
            }
            list.move(op.first, op.last);
        } else {
            if (op.first < 0 || op.last < op.first || op.first > list.size() || op.last >= after.size()) {
                *why = QStringLiteral("insert %1..%2 into a list of %3").arg(op.first).arg(op.last).arg(list.size());
                return false;
            }
            for (int row = op.first; row <= op.last; ++row) {
                list.insert(row, after.at(row));
            }
        }
    }
    return true;
}

int countOps(const Plan &plan, Op::Kind kind) {
    int count = 0;
    for (const Op &op : plan.ops) {
        if (op.kind == kind) {
            count += kind == Op::Move ? 1 : op.last - op.first + 1;
        }
    }
    return count;
}

QStringList letters(const QString &text) {
    QStringList list;
    for (const QChar &c : text) {
        list.append(QString(c));
    }
    return list;
}

// A random list of distinct keys drawn from k0..k(pool-1).
QStringList randomKeys(QRandomGenerator &random, int pool, int length) {
    QStringList all;
    for (int i = 0; i < pool; ++i) {
        all.append(QStringLiteral("k%1").arg(i));
    }
    std::shuffle(all.begin(), all.end(), random);
    return all.mid(0, qMin(length, pool));
}

QVariantMap row(const QString &id, const QString &title, const QVariant &status = QVariant()) {
    QVariantMap map{{QStringLiteral("id"), id}, {QStringLiteral("title"), title}};
    if (status.isValid()) {
        map.insert(QStringLiteral("status"), status);
    }
    return map;
}

QStringList keysOf(const KeyedListModel &model) {
    QStringList keys;
    for (int i = 0; i < model.count(); ++i) {
        keys.append(model.keyAt(i));
    }
    return keys;
}

// What the server sends for one library item, with only the fields the model reads.
QVariantMap libraryItem(const QString &id, const QString &type, const QString &title, int year,
                        const QString &updatedAt, double resumeSeconds = 0.0, const QString &lastPlayedAt = QString()) {
    QVariantMap map{
        {QStringLiteral("id"), id},
        {QStringLiteral("type"), type},
        {QStringLiteral("title"), title},
        {QStringLiteral("year"), year},
        {QStringLiteral("updated_at"), updatedAt},
        {QStringLiteral("runtime_seconds"), 6000},
        {QStringLiteral("poster_url"), QStringLiteral("/artwork/%1.jpg").arg(id)},
    };
    if (resumeSeconds > 0.0) {
        map.insert(QStringLiteral("playback_state"),
                   QVariantMap{{QStringLiteral("resume_seconds"), resumeSeconds},
                               {QStringLiteral("duration_seconds"), 6000.0},
                               {QStringLiteral("watched"), false},
                               {QStringLiteral("last_played_at"), lastPlayedAt}});
    }
    return map;
}

QVariantList sampleLibrary() {
    QVariantList list;
    const QStringList types{QStringLiteral("movie"), QStringLiteral("series"), QStringLiteral("anime")};
    for (int i = 0; i < 24; ++i) {
        // Several items share a year and an update time, so ties in the sorted shelves matter.
        list.append(libraryItem(QStringLiteral("item-%1").arg(i), types.at(i % 3), QStringLiteral("Title %1").arg(i),
                                2000 + (i % 5), QStringLiteral("2026-11-%1T10:00:00Z").arg(10 + (i % 4), 2, 10, QLatin1Char('0')),
                                i % 6 == 0 ? 600.0 + i : 0.0, QStringLiteral("2026-11-20T0%1:00:00Z").arg(i % 7)));
    }
    return list;
}

QStringList idsOf(QAbstractItemModel *model) {
    QStringList ids;
    for (int i = 0; i < model->rowCount(); ++i) {
        ids.append(model->index(i, 0).data(MediaRoles::IdRole).toString());
    }
    return ids;
}

QList<QAbstractItemModel *> shelvesOf(LibraryModel &model) {
    return {model.allModel(), model.moviesModel(), model.seriesModel(),
            model.animeModel(), model.continueWatchingModel(), model.searchModel()};
}

// Every value of every row of `model`, for comparing two models.
QList<QVariantList> contentsOf(QAbstractItemModel *model) {
    QList<QVariantList> rows;
    for (int i = 0; i < model->rowCount(); ++i) {
        QVariantList values;
        for (int role = MediaRoles::IdRole; role <= MediaRoles::ResumeSeasonIdRole; ++role) {   // every role, to the last
            values.append(model->index(i, 0).data(role));
        }
        rows.append(values);
    }
    return rows;
}

// Counts what a model told its views.
struct Told {
    int resets = 0;
    int inserted = 0;
    int removed = 0;
    int moved = 0;
    int dataChanged = 0;
    int layouts = 0;
    int layoutsWithoutHint = 0;
    QList<QMetaObject::Connection> connections;

    explicit Told(QAbstractItemModel *model) {
        connections << QObject::connect(model, &QAbstractItemModel::modelReset, [this] { ++resets; });
        connections << QObject::connect(model, &QAbstractItemModel::rowsInserted,
                                        [this](const QModelIndex &, int first, int last) { inserted += last - first + 1; });
        connections << QObject::connect(model, &QAbstractItemModel::rowsRemoved,
                                        [this](const QModelIndex &, int first, int last) { removed += last - first + 1; });
        connections << QObject::connect(model, &QAbstractItemModel::rowsMoved, [this] { ++moved; });
        connections << QObject::connect(model, &QAbstractItemModel::dataChanged, [this] { ++dataChanged; });
        connections << QObject::connect(
            model, &QAbstractItemModel::layoutChanged,
            [this](const QList<QPersistentModelIndex> &, QAbstractItemModel::LayoutChangeHint hint) {
                ++layouts;
                if (hint != QAbstractItemModel::VerticalSortHint) {
                    ++layoutsWithoutHint;
                }
            });
    }
    ~Told() {
        for (const QMetaObject::Connection &connection : std::as_const(connections)) {
            QObject::disconnect(connection);
        }
    }
    // What makes a QML view throw its rows away and scroll back to the start.
    int rebuilds() const { return resets + layoutsWithoutHint; }
};

// Stands in for a view: it holds what the model has told it, row by row and role by role, and
// nothing else. If it ever differs from the model, a view would be showing something stale:
// a changed value that was never announced, a wrong role, a row put in the wrong place.
class Mirror {
public:
    explicit Mirror(QAbstractItemModel *model) : m_model(model) {
        rereadAll();
        m_connections << QObject::connect(model, &QAbstractItemModel::modelReset, [this] { rereadAll(); });
        m_connections << QObject::connect(model, &QAbstractItemModel::layoutChanged, [this] { rereadAll(); });
        m_connections << QObject::connect(model, &QAbstractItemModel::rowsInserted, [this](const QModelIndex &, int first, int last) {
            for (int row = first; row <= last; ++row) {
                m_rows.insert(row, read(row));
            }
        });
        m_connections << QObject::connect(model, &QAbstractItemModel::rowsRemoved, [this](const QModelIndex &, int first, int last) {
            m_rows.remove(first, last - first + 1);
        });
        m_connections << QObject::connect(
            model, &QAbstractItemModel::rowsMoved,
            [this](const QModelIndex &, int first, int last, const QModelIndex &, int destination) {
                QList<QVariantList> taken;
                for (int row = first; row <= last; ++row) {
                    taken.append(m_rows.takeAt(first));
                }
                int at = destination > first ? destination - (last - first + 1) : destination;
                for (const QVariantList &row : std::as_const(taken)) {
                    m_rows.insert(at++, row);
                }
            });
        m_connections << QObject::connect(
            model, &QAbstractItemModel::dataChanged,
            [this](const QModelIndex &topLeft, const QModelIndex &bottomRight, const QList<int> &roles) {
                for (int row = topLeft.row(); row <= bottomRight.row(); ++row) {
                    for (int i = 0; i < m_roles.size(); ++i) {
                        if (roles.isEmpty() || roles.contains(m_roles.at(i))) {
                            m_rows[row][i] = m_model->index(row, 0).data(m_roles.at(i));
                        }
                    }
                }
            });
    }
    ~Mirror() {
        for (const QMetaObject::Connection &connection : std::as_const(m_connections)) {
            QObject::disconnect(connection);
        }
    }
    bool matches() const {
        if (m_rows.size() != m_model->rowCount()) {
            return false;
        }
        for (int row = 0; row < m_rows.size(); ++row) {
            if (m_rows.at(row) != read(row)) {
                return false;
            }
        }
        return true;
    }

private:
    QVariantList read(int row) const {
        QVariantList values;
        for (int role : m_roles) {
            values.append(m_model->index(row, 0).data(role));
        }
        return values;
    }
    void rereadAll() {
        m_roles = m_model->roleNames().keys();   // role names may change with a reset
        std::sort(m_roles.begin(), m_roles.end());
        m_rows.clear();
        for (int row = 0; row < m_model->rowCount(); ++row) {
            m_rows.append(read(row));
        }
    }

    QAbstractItemModel *m_model;
    QList<int> m_roles;
    QList<QVariantList> m_rows;
    QList<QMetaObject::Connection> m_connections;
};

}  // namespace

class ModelTests final : public QObject {
    Q_OBJECT

private slots:
    void planTurnsOneListIntoTheOther_data();
    void planTurnsOneListIntoTheOther();
    void planHoldsForRandomLists();
    void planMovesAsFewRowsAsItCan();
    void planAsksForAResetWhenRowsCannotBeMatched();
    void longestRunIsIncreasingAndAsLongAsCanBe();

    void keyedModelKeepsRowsThatAreStillThere();
    void keyedModelInsertsRemovesAndMovesWithoutAReset();
    void keyedModelOffersFieldsByNameAndTheWholeRow();
    void keyedModelWidensUndeclaredFieldsWithOneReset();
    void keyedModelFallsBackWhenKeysCannotTellRowsApart();
    void keyedModelTakesTheFirstKeyFieldThatIsSet();
    void keyedModelUpsertPatchAndRemove();
    void keyedModelSkipsEntriesThatAreNotObjects();
    void keyedModelHoldsForRandomLists();
    void keyedModelSurvivesChangesMadeFromHandlers();

    void libraryFirstListIsAResetAndLaterListsAreNot();
    void libraryFetchedAgainUnchangedTellsViewsNothing();
    void libraryChangedItemKeepsItsRowAndNamesItsRoles();
    void libraryNewAndGoneItemsAreInsertedAndRemoved();
    void libraryItemThatChangedPlaceIsTakenOutAndPutBack();
    void libraryShelvesNeverRebuildOnAFetch();
    void libraryEndsExactlyLikeAFreshModel();
    void libraryFallsBackToAResetWhenIdsCannotTellItemsApart();
    void libraryCountChangedFiresAfterEveryList();
    void librarySaysWherePlaybackStoppedAndHowLongTheTitleIs();
    void librarySaysWhichEpisodeASeriesStoppedIn();
    void libraryTakesInAListHandedOverWhileItIsBusy();
    void libraryWorstCaseStaysQuick();
};

void ModelTests::planTurnsOneListIntoTheOther_data() {
    QTest::addColumn<QString>("before");
    QTest::addColumn<QString>("after");
    QTest::newRow("same") << "ABCDE" << "ABCDE";
    QTest::newRow("append") << "ABC" << "ABCDE";
    QTest::newRow("prepend") << "CDE" << "ABCDE";
    QTest::newRow("insert in the middle") << "ABDE" << "ABCDE";
    QTest::newRow("remove first") << "ABCDE" << "BCDE";
    QTest::newRow("remove last") << "ABCDE" << "ABCD";
    QTest::newRow("remove a run") << "ABCDE" << "AE";
    QTest::newRow("first to last") << "ABCDE" << "BCDEA";
    QTest::newRow("last to first") << "ABCDE" << "EABCD";
    QTest::newRow("swap neighbours") << "ABCDE" << "ABDCE";
    QTest::newRow("swap ends") << "ABCDE" << "EBCDA";
    QTest::newRow("reverse") << "ABCDE" << "EDCBA";
    QTest::newRow("move and add and remove") << "ABCDEF" << "XFACYE";
    QTest::newRow("one left") << "ABCDE" << "C";
    QTest::newRow("one kept among new") << "C" << "ABCDE";
}

void ModelTests::planTurnsOneListIntoTheOther() {
    QFETCH(QString, before);
    QFETCH(QString, after);
    const QStringList old = letters(before);
    const QStringList wanted = letters(after);
    for (Reorder reorder : {Reorder::Move, Reorder::RemoveAndInsert}) {
        const Plan plan = KeyedDiff::plan(old, wanted, reorder);
        QVERIFY(!plan.reset);
        QStringList list = old;
        QString why;
        QVERIFY2(applyPlan(list, plan, wanted, &why), qPrintable(why));
        QCOMPARE(list, wanted);
        QCOMPARE(plan.fresh.size(), wanted.size());
        for (int i = 0; i < wanted.size(); ++i) {
            if (!plan.fresh.at(i)) {
                QVERIFY2(old.contains(wanted.at(i)), "a row that was not there before is not marked new");
            } else if (reorder == Reorder::Move) {
                QVERIFY2(!old.contains(wanted.at(i)), "a moved row is marked new");
            }
        }
        if (reorder == Reorder::RemoveAndInsert) {
            QCOMPARE(countOps(plan, Op::Move), 0);
        }
        if (before == after) {
            QVERIFY(plan.ops.isEmpty());
        }
    }
}

void ModelTests::planHoldsForRandomLists() {
    QRandomGenerator random(20261125);
    for (int round = 0; round < 3000; ++round) {
        const int pool = 1 + static_cast<int>(random.bounded(14));
        const QStringList old = randomKeys(random, pool, 1 + static_cast<int>(random.bounded(pool)));
        const QStringList wanted = randomKeys(random, pool, 1 + static_cast<int>(random.bounded(pool)));
        bool shared = false;
        for (const QString &key : old) {
            shared = shared || wanted.contains(key);
        }
        for (Reorder reorder : {Reorder::Move, Reorder::RemoveAndInsert}) {
            const Plan plan = KeyedDiff::plan(old, wanted, reorder);
            QCOMPARE(plan.reset, !shared);
            if (plan.reset) {
                continue;
            }
            QStringList list = old;
            QString why;
            QVERIFY2(applyPlan(list, plan, wanted, &why),
                     qPrintable(why + QStringLiteral(" for ") + old.join(' ') + QStringLiteral(" -> ") + wanted.join(' ')));
            QCOMPARE(list, wanted);
            for (int i = 0; i < wanted.size(); ++i) {
                if (reorder == Reorder::Move) {
                    QCOMPARE(plan.fresh.at(i), !old.contains(wanted.at(i)));
                } else if (!plan.fresh.at(i)) {
                    QVERIFY(old.contains(wanted.at(i)));
                }
            }
        }
    }
}

void ModelTests::planMovesAsFewRowsAsItCan() {
    // One row goes from the front to the back: one move, not four.
    const QStringList old = letters(QStringLiteral("ABCDE"));
    const QStringList wanted = letters(QStringLiteral("BCDEA"));
    const Plan moved = KeyedDiff::plan(old, wanted, Reorder::Move);
    QCOMPARE(moved.ops.size(), 1);
    QCOMPARE(moved.ops.first().kind, Op::Move);
    QCOMPARE(moved.ops.first().first, 0);
    QCOMPARE(moved.ops.first().last, 4);

    // Under a sorting proxy the same change rebuilds that one row and no other.
    const Plan rebuilt = KeyedDiff::plan(old, wanted, Reorder::RemoveAndInsert);
    QCOMPARE(countOps(rebuilt, Op::Remove), 1);
    QCOMPARE(countOps(rebuilt, Op::Insert), 1);
    QCOMPARE(rebuilt.fresh, (QList<bool>{false, false, false, false, true}));

    // In general the rows touched are those outside the longest run that kept its order.
    QRandomGenerator random(7);
    for (int round = 0; round < 500; ++round) {
        QStringList shuffled = randomKeys(random, 12, 12);
        QStringList sorted = shuffled;
        std::sort(sorted.begin(), sorted.end());
        QList<int> places;
        for (const QString &key : std::as_const(shuffled)) {
            places.append(static_cast<int>(sorted.indexOf(key)));
        }
        const int outOfOrder = 12 - static_cast<int>(KeyedDiff::longestIncreasingRun(places).size());
        QVERIFY(countOps(KeyedDiff::plan(shuffled, sorted, Reorder::Move), Op::Move) <= outOfOrder);
        QCOMPARE(countOps(KeyedDiff::plan(shuffled, sorted, Reorder::RemoveAndInsert), Op::Insert), outOfOrder);
    }
}

void ModelTests::planAsksForAResetWhenRowsCannotBeMatched() {
    const QStringList abc = letters(QStringLiteral("ABC"));
    for (Reorder reorder : {Reorder::Move, Reorder::RemoveAndInsert}) {
        QVERIFY(KeyedDiff::plan({}, abc, reorder).reset);
        QVERIFY(KeyedDiff::plan(abc, {}, reorder).reset);
        QVERIFY(KeyedDiff::plan(abc, letters(QStringLiteral("XYZ")), reorder).reset);
        QVERIFY(KeyedDiff::plan(abc, letters(QStringLiteral("ABA")), reorder).reset);
        QVERIFY(KeyedDiff::plan(letters(QStringLiteral("AAB")), abc, reorder).reset);
        QVERIFY(KeyedDiff::plan(abc, QStringList{QStringLiteral("A"), QString(), QStringLiteral("C")}, reorder).reset);
        const Plan nothing = KeyedDiff::plan({}, {}, reorder);
        QVERIFY(!nothing.reset);
        QVERIFY(nothing.ops.isEmpty());
        QVERIFY(nothing.fresh.isEmpty());
    }
    QVERIFY(KeyedDiff::usableKeys({}));
    QVERIFY(KeyedDiff::usableKeys(abc));
    QVERIFY(!KeyedDiff::usableKeys(letters(QStringLiteral("ABA"))));
    QVERIFY(!KeyedDiff::usableKeys({QString()}));
}

void ModelTests::longestRunIsIncreasingAndAsLongAsCanBe() {
    QCOMPARE(KeyedDiff::longestIncreasingRun({}), QList<int>());
    QCOMPARE(KeyedDiff::longestIncreasingRun({5}), QList<int>{0});
    QCOMPARE(KeyedDiff::longestIncreasingRun({0, 1, 2, 3}), (QList<int>{0, 1, 2, 3}));
    QCOMPARE(KeyedDiff::longestIncreasingRun({3, 2, 1, 0}).size(), 1);
    QCOMPARE(KeyedDiff::longestIncreasingRun({1, 2, 3, 0}), (QList<int>{0, 1, 2}));

    QRandomGenerator random(99);
    for (int round = 0; round < 400; ++round) {
        const int length = 1 + static_cast<int>(random.bounded(9));
        QList<int> values;
        for (int i = 0; i < length; ++i) {
            values.append(i);
        }
        std::shuffle(values.begin(), values.end(), random);
        const QList<int> run = KeyedDiff::longestIncreasingRun(values);
        for (int i = 1; i < run.size(); ++i) {
            QVERIFY(run.at(i - 1) < run.at(i));
            QVERIFY(values.at(run.at(i - 1)) < values.at(run.at(i)));
        }
        // The longest by trying every choice of rows.
        int best = 0;
        for (int mask = 1; mask < (1 << length); ++mask) {
            int last = -1;
            int size = 0;
            bool increasing = true;
            for (int i = 0; i < length && increasing; ++i) {
                if (mask & (1 << i)) {
                    increasing = values.at(i) > last;
                    last = values.at(i);
                    ++size;
                }
            }
            if (increasing) {
                best = qMax(best, size);
            }
        }
        QCOMPARE(static_cast<int>(run.size()), best);
    }
}

void ModelTests::keyedModelKeepsRowsThatAreStillThere() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setFields({QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("status")});
    QSignalSpy counts(&model, &KeyedListModel::countChanged);

    {
        Told told(&model);
        model.setItems({row("a", "Alpha", "queued"), row("b", "Beta", "queued"), row("c", "Gamma", "done")});
        QCOMPARE(told.resets, 1);  // from nothing to something: there is nothing to keep
    }
    QCOMPARE(model.count(), 3);
    QCOMPARE(counts.size(), 1);
    QVERIFY(model.keyed());

    const QPersistentModelIndex beta(model.index(1));
    QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);
    Told told(&model);
    model.setItems({row("a", "Alpha", "queued"), row("b", "Beta", "running"), row("c", "Gamma", "done")});
    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(told.inserted + told.removed + told.moved, 0);
    QCOMPARE(changed.size(), 1);
    QCOMPARE(changed.first().at(0).toModelIndex().row(), 1);
    QCOMPARE(changed.first().at(1).toModelIndex().row(), 1);
    const QList<int> roles = changed.first().at(2).value<QList<int>>();
    QVERIFY(roles.contains(KeyedListModel::RowRole));
    QVERIFY(roles.contains(KeyedListModel::FirstFieldRole + 2));   // status
    QVERIFY(!roles.contains(KeyedListModel::FirstFieldRole + 1));  // title did not change
    QVERIFY(beta.isValid());
    QCOMPARE(beta.row(), 1);
    QCOMPARE(beta.data(KeyedListModel::FirstFieldRole + 2).toString(), QStringLiteral("running"));
    QCOMPARE(counts.size(), 1);  // the count did not change

    // The same list again: nothing at all.
    changed.clear();
    model.setItems({row("a", "Alpha", "queued"), row("b", "Beta", "running"), row("c", "Gamma", "done")});
    QCOMPARE(changed.size(), 0);
    QCOMPARE(told.rebuilds(), 0);

    // Neighbouring changed rows are told in one go.
    model.setItems({row("a", "Alpha!", "queued"), row("b", "Beta", "done"), row("c", "Gamma", "done")});
    QCOMPARE(changed.size(), 1);
    QCOMPARE(changed.first().at(0).toModelIndex().row(), 0);
    QCOMPARE(changed.first().at(1).toModelIndex().row(), 1);
}

void ModelTests::keyedModelInsertsRemovesAndMovesWithoutAReset() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setFields({QStringLiteral("id"), QStringLiteral("title")});
    model.setItems({row("a", "A"), row("b", "B"), row("c", "C"), row("d", "D")});
    const QPersistentModelIndex a(model.index(0));
    const QPersistentModelIndex d(model.index(3));
    QSignalSpy counts(&model, &KeyedListModel::countChanged);

    Told told(&model);
    // b goes, e arrives at the front, a moves to the end.
    model.setItems({row("e", "E"), row("c", "C"), row("d", "D"), row("a", "A")});
    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(told.removed, 1);
    QCOMPARE(told.inserted, 1);
    QCOMPARE(told.moved, 1);
    QCOMPARE(told.dataChanged, 0);
    QCOMPARE(keysOf(model), (QStringList{"e", "c", "d", "a"}));
    QVERIFY(a.isValid());
    QCOMPARE(a.row(), 3);  // the same row, followed to its new place
    QCOMPARE(d.row(), 2);
    QCOMPARE(counts.size(), 0);  // four before, four after

    model.setItems({row("c", "C")});
    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(keysOf(model), QStringList{"c"});
    QCOMPARE(counts.size(), 1);
    QVERIFY(!a.isValid());

    model.clear();
    QCOMPARE(model.count(), 0);
    QCOMPARE(counts.size(), 2);
    model.clear();
    QCOMPARE(counts.size(), 2);
}

void ModelTests::keyedModelOffersFieldsByNameAndTheWholeRow() {
    KeyedListModel model;
    model.setFields({QStringLiteral("id"), QStringLiteral("title"), QString(), QStringLiteral("title"), QStringLiteral("modelData")});
    QCOMPARE(model.fields(), (QStringList{"id", "title"}));
    const QHash<int, QByteArray> names = model.roleNames();
    QCOMPARE(names.size(), 3);
    QCOMPARE(names.value(KeyedListModel::RowRole), QByteArray("modelData"));
    QCOMPARE(names.value(KeyedListModel::FirstFieldRole), QByteArray("id"));
    QCOMPARE(names.value(KeyedListModel::FirstFieldRole + 1), QByteArray("title"));

    QVariantMap item = row("42", "Answer");
    item.insert(QStringLiteral("extra"), QVariantList{1, 2});
    model.setItems({item});
    QCOMPARE(model.fields(), (QStringList{"id", "title"}));  // declared fields are never widened
    QCOMPARE(model.index(0).data(KeyedListModel::FirstFieldRole + 1).toString(), QStringLiteral("Answer"));
    QCOMPARE(model.index(0).data(KeyedListModel::RowRole).toMap(), item);
    QCOMPARE(model.get(0), item);
    QCOMPARE(model.get(5), QVariantMap());
    QCOMPARE(model.keyAt(0), QStringLiteral("42"));
    QCOMPARE(model.indexOfKey(QStringLiteral("42")), 0);
    QCOMPARE(model.indexOfKey(QStringLiteral("nope")), -1);
    QCOMPARE(model.indexOfKey(QString()), -1);
    QCOMPARE(model.toList(), QVariantList{item});
    QVERIFY(!model.index(0).data(Qt::DisplayRole).isValid());
    QVERIFY(!model.index(3).data(KeyedListModel::RowRole).isValid());

    // A field outside the declared ones still changes the whole-row role.
    QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);
    item.insert(QStringLiteral("extra"), QVariantList{1, 2, 3});
    model.setItems({item});
    QCOMPARE(changed.size(), 1);
    QCOMPARE(changed.first().at(2).value<QList<int>>(), QList<int>{KeyedListModel::RowRole});

    // Numbers work as keys.
    model.setItems({QVariantMap{{"id", 7}, {"title", "Seven"}}});
    QCOMPARE(model.keyAt(0), QStringLiteral("7"));
}

void ModelTests::keyedModelWidensUndeclaredFieldsWithOneReset() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QSignalSpy fields(&model, &KeyedListModel::fieldsChanged);
    model.setItems({row("a", "A"), row("b", "B", "queued")});
    QCOMPARE(model.fields(), (QStringList{"id", "status", "title"}));
    QCOMPARE(fields.size(), 1);

    Told told(&model);
    model.setItems({row("a", "A2"), row("b", "B", "done")});
    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(fields.size(), 1);

    QVariantMap wider = row("a", "A2");
    wider.insert(QStringLiteral("eta"), 12);
    model.setItems({wider, row("b", "B", "done")});
    QCOMPARE(told.resets, 1);
    QCOMPARE(model.fields(), (QStringList{"id", "status", "title", "eta"}));
    QCOMPARE(fields.size(), 2);
    QCOMPARE(model.index(0).data(KeyedListModel::FirstFieldRole + 3).toInt(), 12);

    // upsert and patch widen in the same way.
    QVariantMap another = row("c", "C");
    another.insert(QStringLiteral("size"), 5);
    QVERIFY(model.upsert(another));
    QVERIFY(model.fields().contains(QStringLiteral("size")));
    QVERIFY(model.patch(QStringLiteral("c"), {{QStringLiteral("speed"), 9}}));
    QVERIFY(model.fields().contains(QStringLiteral("speed")));
    QCOMPARE(model.get(2).value(QStringLiteral("speed")).toInt(), 9);

    // Declaring fields afterwards fixes them; clearing the declaration derives them again.
    model.setFields({QStringLiteral("title")});
    QCOMPARE(model.fields(), QStringList{"title"});
    model.setFields({});
    QVERIFY(model.fields().contains(QStringLiteral("eta")));
}

void ModelTests::keyedModelFallsBackWhenKeysCannotTellRowsApart() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setFields({QStringLiteral("id"), QStringLiteral("title")});
    QSignalSpy keyed(&model, &KeyedListModel::keyedChanged);
    model.setItems({row("a", "A"), row("b", "B")});
    QVERIFY(model.keyed());

    Told told(&model);
    model.setItems({row("a", "A"), row("a", "A again"), QVariantMap{{"title", "No id"}}});
    QVERIFY(!model.keyed());
    QCOMPARE(keyed.size(), 1);
    QCOMPARE(model.count(), 3);  // the rows are still shown
    QCOMPARE(told.resets, 1);
    QCOMPARE(model.get(2).value(QStringLiteral("title")).toString(), QStringLiteral("No id"));

    model.setItems({row("a", "A"), row("b", "B")});
    QVERIFY(model.keyed());
    QCOMPARE(keyed.size(), 2);
    QCOMPARE(told.resets, 2);

    model.setItems({row("a", "A"), row("b", "B2")});
    QCOMPARE(told.resets, 2);
}

void ModelTests::keyedModelTakesTheFirstKeyFieldThatIsSet() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QSignalSpy keyFields(&model, &KeyedListModel::keyFieldsChanged);
    QCOMPARE(model.keyFields(), QStringList{"id"});
    model.setKeyFields({QStringLiteral("intentId"), QStringLiteral("id"), QString(), QStringLiteral("id")});
    QCOMPARE(model.keyFields(), (QStringList{"intentId", "id"}));
    QCOMPARE(keyFields.size(), 1);
    model.setKeyFields({QStringLiteral("intentId"), QStringLiteral("id")});
    QCOMPARE(keyFields.size(), 1);

    model.setItems({QVariantMap{{"intentId", "i-1"}, {"id", "x"}, {"title", "One"}},
                    QVariantMap{{"intentId", ""}, {"id", "r-2"}, {"title", "Two"}},
                    QVariantMap{{"intentId", QVariant()}, {"id", 3}, {"title", "Three"}}});
    QCOMPARE(keysOf(model), (QStringList{"i-1", "r-2", "3"}));
    QVERIFY(model.keyed());

    // Changing what identifies a row starts the views again and re-keys the rows.
    Told told(&model);
    model.setKeyFields({QStringLiteral("title")});
    QCOMPARE(told.resets, 1);
    QCOMPARE(keysOf(model), (QStringList{"One", "Two", "Three"}));

    model.setKeyFields({});
    QVERIFY(!model.keyed());
}

void ModelTests::keyedModelUpsertPatchAndRemove() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setFields({QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("status")});
    QSignalSpy counts(&model, &KeyedListModel::countChanged);
    Told told(&model);

    QVERIFY(model.upsert(row("a", "A", "queued")));
    QVERIFY(model.upsert(row("b", "B", "queued")));
    QCOMPARE(told.inserted, 2);
    QCOMPARE(counts.size(), 2);
    QVERIFY(!model.upsert(QVariantMap{{"title", "No key"}}));

    QVERIFY(model.upsert(row("a", "A", "running")));
    QCOMPARE(model.count(), 2);
    QCOMPARE(told.dataChanged, 1);
    QVERIFY(model.upsert(row("a", "A", "running")));  // nothing new
    QCOMPARE(told.dataChanged, 1);

    QVERIFY(model.patch(QStringLiteral("b"), {{QStringLiteral("status"), QStringLiteral("done")}}));
    QCOMPARE(model.get(1), row("b", "B", "done"));
    QCOMPARE(told.dataChanged, 2);
    QVERIFY(!model.patch(QStringLiteral("zzz"), {{QStringLiteral("status"), QStringLiteral("done")}}));
    QVERIFY(!model.patch(QStringLiteral("b"), {{QStringLiteral("id"), QStringLiteral("other")}}));
    QCOMPARE(model.keyAt(1), QStringLiteral("b"));

    QVERIFY(model.removeKey(QStringLiteral("a")));
    QVERIFY(!model.removeKey(QStringLiteral("a")));
    QCOMPARE(keysOf(model), QStringList{"b"});
    QCOMPARE(told.removed, 1);
    QCOMPARE(counts.size(), 3);
    QCOMPARE(told.rebuilds(), 0);
}

void ModelTests::keyedModelSkipsEntriesThatAreNotObjects() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setItems({row("a", "A"), QVariant(5), QVariant(), QVariant(QStringLiteral("text")), QVariantMap(), row("b", "B")});
    QCOMPARE(keysOf(model), (QStringList{"a", "b"}));
    QVERIFY(model.keyed());
    model.setItems({});
    QCOMPARE(model.count(), 0);
    model.setItems({});
    QCOMPARE(model.count(), 0);
}

void ModelTests::keyedModelHoldsForRandomLists() {
    KeyedListModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setFields({QStringLiteral("id"), QStringLiteral("title")});
    Mirror mirror(&model);
    QRandomGenerator random(4242);
    QStringList previous;
    for (int round = 0; round < 600; ++round) {
        const QStringList keys = randomKeys(random, 10, static_cast<int>(random.bounded(11)));
        QVariantList items;
        for (const QString &key : keys) {
            items.append(row(key, QStringLiteral("t%1").arg(random.bounded(3))));
        }
        bool shared = false;
        for (const QString &key : keys) {
            shared = shared || previous.contains(key);
        }
        Told told(&model);
        model.setItems(items);
        QCOMPARE(model.toList(), items);
        QCOMPARE(keysOf(model), keys);
        // A reset only when there is nothing to keep.
        QCOMPARE(told.resets, shared || (previous.isEmpty() && keys.isEmpty()) ? 0 : 1);
        QCOMPARE(told.layouts, 0);
        QVERIFY2(mirror.matches(), "a view following the model's signals would show something else");
        previous = keys;
    }
}

void ModelTests::keyedModelSurvivesChangesMadeFromHandlers() {
    // A row that removes itself when it is done: the removal arrives while the list that says
    // "done" is still being taken in.
    {
        KeyedListModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        model.setFields({QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("status")});
        Mirror mirror(&model);
        model.setItems({row("a", "A", "running"), row("b", "B", "running"), row("c", "C", "running"), row("d", "D", "running")});
        int handled = 0;
        connect(&model, &QAbstractItemModel::dataChanged, this,
                [&model, &handled](const QModelIndex &topLeft, const QModelIndex &bottomRight) {
                    ++handled;
                    QStringList done;
                    for (int r = topLeft.row(); r <= bottomRight.row(); ++r) {
                        if (model.get(r).value(QStringLiteral("status")).toString() == QLatin1String("done")) {
                            done.append(model.keyAt(r));
                        }
                    }
                    for (const QString &key : std::as_const(done)) {
                        QVERIFY(model.removeKey(key));   // accepted now, carried out once the list is in
                    }
                });
        model.setItems({row("a", "A", "done"), row("b", "B", "running"), row("c", "C", "done"), row("d", "D", "running")});
        QVERIFY(handled >= 2);
        QCOMPARE(keysOf(model), (QStringList{"b", "d"}));
        QCOMPARE(model.toList(), (QVariantList{row("b", "B", "running"), row("d", "D", "running")}));
        QVERIFY(mirror.matches());
        for (int r = 0; r < model.count(); ++r) {
            QCOMPARE(model.get(r).value(QStringLiteral("id")).toString(), model.keyAt(r));
        }
    }

    // A handler that reacts to new rows by changing others, and one that hands in another list.
    {
        KeyedListModel model;
        QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
        model.setFields({QStringLiteral("id"), QStringLiteral("title"), QStringLiteral("status")});
        Mirror mirror(&model);
        model.setItems({row("a", "A", "x"), row("b", "B", "x"), row("c", "C", "x")});
        bool once = true;
        connect(&model, &QAbstractItemModel::rowsInserted, this, [&model, &once] {
            if (!once) {
                return;
            }
            once = false;
            model.removeKey(QStringLiteral("b"));
            model.patch(QStringLiteral("c"), {{QStringLiteral("status"), QStringLiteral("patched")}});
            model.upsert(row("z", "Z", "new"));
        });
        // e and f arrive in two separate places, a leaves, c changes.
        model.setItems({row("e", "E", "x"), row("b", "B", "x"), row("f", "F", "x"), row("c", "C", "y")});
        QCOMPARE(keysOf(model), (QStringList{"e", "f", "c", "z"}));
        QCOMPARE(model.get(2).value(QStringLiteral("status")).toString(), QStringLiteral("patched"));
        QVERIFY(mirror.matches());

        once = true;
        QObject::disconnect(&model, &QAbstractItemModel::rowsInserted, this, nullptr);
        connect(&model, &QAbstractItemModel::rowsRemoved, this, [&model, &once] {
            if (once) {
                once = false;
                model.setItems({row("q", "Q", "x"), row("e", "E", "last")});
            }
        });
        model.setItems({row("f", "F", "x"), row("c", "C", "y"), row("e", "E", "x")});
        QCOMPARE(model.toList(), (QVariantList{row("q", "Q", "x"), row("e", "E", "last")}));   // the list handed in last wins
        QVERIFY(mirror.matches());
    }

    // A row removed by hand makes the keys usable again.
    KeyedListModel model;
    model.setFields({QStringLiteral("id"), QStringLiteral("title")});
    model.setItems({row("a", "A"), row("a", "A again"), row("b", "B")});
    QVERIFY(!model.keyed());
    QVERIFY(model.removeKey(QStringLiteral("a")));
    QVERIFY(model.keyed());
}

void ModelTests::libraryFirstListIsAResetAndLaterListsAreNot() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    Told told(&model);
    model.setItems(sampleLibrary());
    QCOMPARE(told.resets, 1);
    QCOMPARE(model.count(), 24);
    QCOMPARE(model.get(0).value(QStringLiteral("mediaId")).toString(), QStringLiteral("item-0"));
    QCOMPARE(model.indexOfId(QStringLiteral("item-5")), 5);

    model.setItems(sampleLibrary());
    QCOMPARE(told.resets, 1);

    // An emptied library, and a library with none of the same items, start again.
    model.setItems({});
    QCOMPARE(told.resets, 2);
    QCOMPARE(model.count(), 0);
    model.setItems(sampleLibrary());
    QCOMPARE(told.resets, 3);
    model.setItems({libraryItem("other-1", "movie", "Other", 2020, "2026-11-01T00:00:00Z")});
    QCOMPARE(told.resets, 4);
    QCOMPARE(model.count(), 1);
}

// How far in and how long, kept as the server sent them, so a screen can say how much is left.
// For a series the server reports the episode playback stopped in.
// For a series in progress the server's list names the episode and its season by id. The model
// keeps both, so a screen can ask for the episode's number and name.
void ModelTests::librarySaysWhichEpisodeASeriesStoppedIn() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    const auto stoppedIn = [](QVariantMap item, const QString &itemType, const QString &episode, const QVariant &season, bool watched = false) {
        QVariantMap state = item.value(QStringLiteral("playback_state")).toMap();
        state.insert(QStringLiteral("item_type"), itemType);
        state.insert(QStringLiteral("item_id"), episode);
        state.insert(QStringLiteral("season_id"), season);
        state.insert(QStringLiteral("watched"), watched);
        item.insert(QStringLiteral("playback_state"), state);
        return item;
    };
    const QVariantMap show = libraryItem(QStringLiteral("b"), QStringLiteral("series"), QStringLiteral("B"), 2021,
                                         QStringLiteral("2026-11-19 10:00:00"), 1380.0, QStringLiteral("2026-11-19 09:00:00"));
    const QVariantMap film = libraryItem(QStringLiteral("a"), QStringLiteral("movie"), QStringLiteral("A"), 2020,
                                         QStringLiteral("2026-11-20 10:00:00"), 1500.0, QStringLiteral("2026-11-20 09:00:00"));
    QVariantList list{
        stoppedIn(film, QStringLiteral("movie"), QStringLiteral("a"), QVariant()),
        stoppedIn(show, QStringLiteral("episode"), QStringLiteral("ep-4"), QStringLiteral("season-2")),
        libraryItem(QStringLiteral("c"), QStringLiteral("series"), QStringLiteral("C"), 2022, QStringLiteral("2026-11-18 10:00:00")),
    };
    model.setItems(list);
    QCOMPARE(model.roleNames().value(MediaRoles::ResumeEpisodeIdRole), QByteArray("resumeEpisodeId"));
    QCOMPARE(model.roleNames().value(MediaRoles::ResumeSeasonIdRole), QByteArray("resumeSeasonId"));
    const QModelIndex second = model.index(1, 0);
    QCOMPARE(second.data(MediaRoles::ResumeEpisodeIdRole).toString(), QStringLiteral("ep-4"));
    QCOMPARE(second.data(MediaRoles::ResumeSeasonIdRole).toString(), QStringLiteral("season-2"));
    QCOMPARE(model.get(1).value(QStringLiteral("resumeEpisodeId")).toString(), QStringLiteral("ep-4"));
    QCOMPARE(model.get(1).value(QStringLiteral("resumeSeasonId")).toString(), QStringLiteral("season-2"));
    // a film in progress names no episode, and a series nobody has started names none either
    QCOMPARE(model.index(0, 0).data(MediaRoles::ResumeEpisodeIdRole).toString(), QString());
    QCOMPARE(model.index(0, 0).data(MediaRoles::ResumeSeasonIdRole).toString(), QString());
    QCOMPARE(model.index(2, 0).data(MediaRoles::ResumeEpisodeIdRole).toString(), QString());
    QCOMPARE(model.get(0).value(QStringLiteral("resumeEpisodeId")).toString(), QString());

    // The next episode of the same season: the row stays and says the episode changed, not the season.
    Told told(&model);
    QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);
    list[1] = stoppedIn(show, QStringLiteral("episode"), QStringLiteral("ep-5"), QStringLiteral("season-2"));
    model.setItems(list);
    QCOMPARE(told.resets, 0);
    QCOMPARE(changed.count(), 1);
    const QList<int> roles = changed.first().at(2).value<QList<int>>();
    QVERIFY(roles.contains(MediaRoles::ResumeEpisodeIdRole));
    QVERIFY(!roles.contains(MediaRoles::ResumeSeasonIdRole));
    QCOMPARE(second.data(MediaRoles::ResumeEpisodeIdRole).toString(), QStringLiteral("ep-5"));

    // The same episode, said to be in another season: only the season is reported, and it is kept.
    changed.clear();
    list[1] = stoppedIn(show, QStringLiteral("episode"), QStringLiteral("ep-5"), QStringLiteral("season-3"));
    model.setItems(list);
    QCOMPARE(changed.count(), 1);
    const QList<int> seasonOnly = changed.first().at(2).value<QList<int>>();
    QVERIFY(seasonOnly.contains(MediaRoles::ResumeSeasonIdRole));
    QVERIFY(!seasonOnly.contains(MediaRoles::ResumeEpisodeIdRole));
    QCOMPARE(second.data(MediaRoles::ResumeSeasonIdRole).toString(), QStringLiteral("season-3"));
    QCOMPARE(model.get(1).value(QStringLiteral("resumeSeasonId")).toString(), QStringLiteral("season-3"));

    // An episode with no season named: the episode is kept, the season is empty.
    list[1] = stoppedIn(show, QStringLiteral("episode"), QStringLiteral("ep-9"), QVariant());
    model.setItems(list);
    QCOMPARE(second.data(MediaRoles::ResumeEpisodeIdRole).toString(), QStringLiteral("ep-9"));
    QCOMPARE(second.data(MediaRoles::ResumeSeasonIdRole).toString(), QString());

    // Finished: nothing is in progress, so no episode is named.
    list[1] = stoppedIn(show, QStringLiteral("episode"), QStringLiteral("ep-9"), QStringLiteral("season-2"), true);
    model.setItems(list);
    QCOMPARE(second.data(MediaRoles::ResumeEpisodeIdRole).toString(), QString());
    QCOMPARE(second.data(MediaRoles::ResumeSeasonIdRole).toString(), QString());
}

void ModelTests::librarySaysWherePlaybackStoppedAndHowLongTheTitleIs() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QVariantList list{
        libraryItem(QStringLiteral("a"), QStringLiteral("movie"), QStringLiteral("A"), 2020, QStringLiteral("2026-11-20 10:00:00"),
                    1500.0, QStringLiteral("2026-11-20 09:00:00")),
        libraryItem(QStringLiteral("b"), QStringLiteral("series"), QStringLiteral("B"), 2021, QStringLiteral("2026-11-19 10:00:00")),
    };
    model.setItems(list);
    QCOMPARE(model.roleNames().value(MediaRoles::ResumeSecondsRole), QByteArray("resumeSeconds"));
    QCOMPARE(model.roleNames().value(MediaRoles::DurationSecondsRole), QByteArray("durationSeconds"));
    const QModelIndex first = model.index(0, 0);
    const QModelIndex second = model.index(1, 0);
    QCOMPARE(first.data(MediaRoles::ResumeSecondsRole).toInt(), 1500);
    QCOMPARE(first.data(MediaRoles::DurationSecondsRole).toInt(), 6000);
    QCOMPARE(model.get(0).value(QStringLiteral("resumeSeconds")).toInt(), 1500);
    QCOMPARE(model.get(0).value(QStringLiteral("durationSeconds")).toInt(), 6000);
    QCOMPARE(first.data(MediaRoles::ProgressRole).toDouble(), 0.25);   // worked out from them, as before
    QCOMPARE(second.data(MediaRoles::ResumeSecondsRole).toInt(), 0);   // nothing in progress: both are 0
    QCOMPARE(second.data(MediaRoles::DurationSecondsRole).toInt(), 0);

    // Playback moved on: the row stays and says which two values changed (and the fraction with them).
    Told told(&model);
    QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);
    list[0] = libraryItem(QStringLiteral("a"), QStringLiteral("movie"), QStringLiteral("A"), 2020, QStringLiteral("2026-11-20 10:00:00"),
                          3000.0, QStringLiteral("2026-11-20 09:00:00"));
    model.setItems(list);
    QCOMPARE(told.resets, 0);
    QCOMPARE(changed.count(), 1);
    const QList<int> roles = changed.first().at(2).value<QList<int>>();
    QVERIFY(roles.contains(MediaRoles::ResumeSecondsRole));
    QVERIFY(!roles.contains(MediaRoles::DurationSecondsRole));
    QVERIFY(roles.contains(MediaRoles::ProgressRole));
    QCOMPARE(first.data(MediaRoles::ResumeSecondsRole).toInt(), 3000);

    // A finished title carries a state too, marked watched: nothing is in progress.
    QVariantMap done = libraryItem(QStringLiteral("a"), QStringLiteral("movie"), QStringLiteral("A"), 2020,
                                   QStringLiteral("2026-11-20 10:00:00"));
    done.insert(QStringLiteral("playback_state"),
                QVariantMap{{QStringLiteral("resume_seconds"), 5900.0}, {QStringLiteral("duration_seconds"), 6000.0},
                            {QStringLiteral("watched"), true}});
    list[0] = done;
    model.setItems(list);
    QCOMPARE(model.index(0, 0).data(MediaRoles::ResumeSecondsRole).toInt(), 0);
    QCOMPARE(model.index(0, 0).data(MediaRoles::DurationSecondsRole).toInt(), 0);
    QCOMPARE(model.index(0, 0).data(MediaRoles::ProgressRole).toDouble(), 0.0);

    // The server's own fraction wins over the one worked out here, and the two values are kept beside it.
    QVariantMap both = libraryItem(QStringLiteral("a"), QStringLiteral("movie"), QStringLiteral("A"), 2020,
                                   QStringLiteral("2026-11-20 10:00:00"), 1500.0, QStringLiteral("2026-11-20 09:00:00"));
    both.insert(QStringLiteral("progress"), 0.4);
    list[0] = both;
    model.setItems(list);
    QCOMPARE(model.index(0, 0).data(MediaRoles::ProgressRole).toDouble(), 0.4);
    QCOMPARE(model.index(0, 0).data(MediaRoles::ResumeSecondsRole).toInt(), 1500);
}

void ModelTests::libraryFetchedAgainUnchangedTellsViewsNothing() {
    LibraryModel model;
    model.setItems(sampleLibrary());
    QList<std::shared_ptr<Told>> told{std::make_shared<Told>(&model)};
    for (QAbstractItemModel *shelf : shelvesOf(model)) {
        told.append(std::make_shared<Told>(shelf));
    }
    for (int i = 0; i < 3; ++i) {
        model.setItems(sampleLibrary());
    }
    for (const std::shared_ptr<Told> &one : std::as_const(told)) {
        QCOMPARE(one->resets, 0);
        QCOMPARE(one->layouts, 0);
        QCOMPARE(one->inserted, 0);
        QCOMPARE(one->removed, 0);
        QCOMPARE(one->moved, 0);
        QCOMPARE(one->dataChanged, 0);
    }
}

void ModelTests::libraryChangedItemKeepsItsRowAndNamesItsRoles() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    QAbstractItemModel *continueWatching = model.continueWatchingModel();
    QAbstractItemModelTester shelfTester(continueWatching, QAbstractItemModelTester::FailureReportingMode::QtTest);
    const int watchingBefore = continueWatching->rowCount();
    QVERIFY(!idsOf(continueWatching).contains(QStringLiteral("item-7")));

    const QPersistentModelIndex seven(model.index(7));
    QSignalSpy changed(&model, &QAbstractItemModel::dataChanged);
    Told told(&model);
    Told shelfTold(continueWatching);

    // Someone watched ten minutes of item 7.
    list[7] = libraryItem("item-7", "series", "Title 7", 2002, "2026-11-13T10:00:00Z", 600.0, "2026-11-25T09:00:00Z");
    model.setItems(list);

    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(told.inserted + told.removed, 0);
    QCOMPARE(changed.size(), 1);
    QCOMPARE(changed.first().at(0).toModelIndex().row(), 7);
    QCOMPARE(changed.first().at(1).toModelIndex().row(), 7);
    QList<int> roles = changed.first().at(2).value<QList<int>>();
    std::sort(roles.begin(), roles.end());
    // the fraction, when it was played, and since milestone 4 where it stopped and how long it is
    QCOMPARE(roles, (QList<int>{MediaRoles::ProgressRole, MediaRoles::LastPlayedAtRole,
                                MediaRoles::ResumeSecondsRole, MediaRoles::DurationSecondsRole}));
    QCOMPARE(seven.row(), 7);
    QCOMPARE(seven.data(MediaRoles::ProgressRole).toDouble(), 0.1);

    // It joins Continue Watching as one new card at the front; the shelf is not rebuilt.
    QCOMPARE(shelfTold.rebuilds(), 0);
    QCOMPARE(shelfTold.inserted, 1);
    QCOMPARE(continueWatching->rowCount(), watchingBefore + 1);
    QCOMPARE(idsOf(continueWatching).first(), QStringLiteral("item-7"));

    // An item already on the shelf that is watched again goes to the front. Its own card is
    // taken out and put back; the shelf is not re-sorted around it, which would hand every card
    // between the two places a different item.
    QVERIFY(idsOf(continueWatching).indexOf(QStringLiteral("item-12")) > 0);
    list[12] = libraryItem("item-12", "movie", "Title 12", 2002, "2026-11-10T10:00:00Z", 900.0, "2026-11-25T10:00:00Z");
    model.setItems(list);
    QCOMPARE(shelfTold.rebuilds(), 0);
    QCOMPARE(shelfTold.layouts, 0);
    QCOMPARE(shelfTold.removed, 1);
    QCOMPARE(shelfTold.inserted, 2);
    QCOMPARE(told.removed, 1);
    QCOMPARE(told.inserted, 1);
    QCOMPARE(model.indexOfId(QStringLiteral("item-12")), 12);  // its place in the server's order is the same
    QCOMPARE(idsOf(continueWatching).first(), QStringLiteral("item-12"));

    // Watched a little more while already first: nothing moves, so the card is updated in place.
    changed.clear();
    list[12] = libraryItem("item-12", "movie", "Title 12", 2002, "2026-11-10T10:00:00Z", 1500.0, "2026-11-25T11:00:00Z");
    model.setItems(list);
    QCOMPARE(changed.size(), 1);
    QCOMPARE(shelfTold.removed, 1);
    QCOMPARE(shelfTold.inserted, 2);
    QCOMPARE(shelfTold.layouts, 0);

    // Finished: it leaves the shelf as one removed card. Its row in the library is only told
    // that it changed, so its card on the films shelf stays the same card.
    changed.clear();
    QVariantMap finished = libraryItem("item-12", "movie", "Title 12", 2002, "2026-11-10T10:00:00Z");
    list[12] = finished;
    model.setItems(list);
    QCOMPARE(shelfTold.rebuilds(), 0);
    QCOMPARE(shelfTold.layouts, 0);
    QCOMPARE(shelfTold.removed, 2);
    QCOMPARE(shelfTold.inserted, 2);
    QCOMPARE(told.removed, 1);
    QCOMPARE(told.inserted, 1);
    QCOMPARE(changed.size(), 1);
    QVERIFY(!idsOf(continueWatching).contains(QStringLiteral("item-12")));
}

void ModelTests::libraryNewAndGoneItemsAreInsertedAndRemoved() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    QAbstractItemModel *movies = model.moviesModel();
    QAbstractItemModelTester shelfTester(movies, QAbstractItemModelTester::FailureReportingMode::QtTest);
    const QStringList moviesBefore = idsOf(movies);
    Told told(&model);
    Told shelfTold(movies);

    list.removeAt(3);  // a movie leaves
    list.prepend(libraryItem("new-1", "movie", "Brand New", 2026, "2026-11-25T12:00:00Z"));
    model.setItems(list);

    QCOMPARE(told.rebuilds(), 0);
    QCOMPARE(told.removed, 1);
    QCOMPARE(told.inserted, 1);
    QCOMPARE(told.dataChanged, 0);
    QCOMPARE(model.count(), 24);
    QCOMPARE(model.get(0).value(QStringLiteral("mediaId")).toString(), QStringLiteral("new-1"));
    QCOMPARE(model.indexOfId(QStringLiteral("item-3")), -1);

    QCOMPARE(shelfTold.rebuilds(), 0);
    QCOMPARE(shelfTold.removed, 1);
    QCOMPARE(shelfTold.inserted, 1);
    QStringList moviesAfter = moviesBefore;
    moviesAfter.removeAll(QStringLiteral("item-3"));
    moviesAfter.prepend(QStringLiteral("new-1"));  // newest update time sorts first
    QCOMPARE(idsOf(movies), moviesAfter);
}

void ModelTests::libraryItemThatChangedPlaceIsTakenOutAndPutBack() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    Told told(&model);
    QList<std::shared_ptr<Told>> shelvesTold;
    for (QAbstractItemModel *shelf : shelvesOf(model)) {
        shelvesTold.append(std::make_shared<Told>(shelf));
    }

    list.move(9, 0);  // the server now lists item 9 first
    model.setItems(list);

    QCOMPARE(told.moved, 0);
    QCOMPARE(told.layouts, 0);
    QCOMPARE(told.resets, 0);
    QCOMPARE(told.removed, 1);
    QCOMPARE(told.inserted, 1);
    QCOMPARE(model.get(0).value(QStringLiteral("mediaId")).toString(), QStringLiteral("item-9"));
    QCOMPARE(model.indexOfId(QStringLiteral("item-0")), 1);
    for (const std::shared_ptr<Told> &shelf : std::as_const(shelvesTold)) {
        QCOMPARE(shelf->rebuilds(), 0);
        QVERIFY(shelf->removed <= 1);
        QVERIFY(shelf->inserted <= 1);
    }
}

void ModelTests::libraryShelvesNeverRebuildOnAFetch() {
    LibraryModel model;
    QList<std::shared_ptr<QAbstractItemModelTester>> testers;
    QList<std::shared_ptr<Told>> told;
    model.setItems(sampleLibrary());
    model.setSearchQuery(QStringLiteral("Title 1"));
    QList<std::shared_ptr<Mirror>> mirrors{std::make_shared<Mirror>(&model)};
    for (QAbstractItemModel *shelf : shelvesOf(model)) {
        testers.append(std::make_shared<QAbstractItemModelTester>(shelf, QAbstractItemModelTester::FailureReportingMode::QtTest));
        told.append(std::make_shared<Told>(shelf));
        mirrors.append(std::make_shared<Mirror>(shelf));
    }

    QRandomGenerator random(1125);
    QVariantList list = sampleLibrary();
    int extra = 0;
    for (int round = 0; round < 200; ++round) {
        const int what = static_cast<int>(random.bounded(5));
        const int at = static_cast<int>(random.bounded(list.size()));
        if (what == 0 && list.size() > 6) {
            list.removeAt(at);
        } else if (what == 1) {
            const int number = extra++;
            list.insert(at, libraryItem(QStringLiteral("extra-%1").arg(number), random.bounded(2) ? "movie" : "anime",
                                        QStringLiteral("Title 1%1").arg(number), 2010 + static_cast<int>(random.bounded(3)),
                                        QStringLiteral("2026-11-2%1T00:00:00Z").arg(random.bounded(5))));
        } else if (what == 2) {
            list.move(at, static_cast<int>(random.bounded(list.size())));
        } else {
            QVariantMap item = list.at(at).toMap();
            const double seconds = random.bounded(2) ? 0.0 : 100.0 + random.bounded(5000);
            list[at] = libraryItem(item.value("id").toString(), item.value("type").toString(),
                                   what == 3 ? item.value("title").toString() : QStringLiteral("Title 1 again"),
                                   item.value("year").toInt(), QStringLiteral("2026-11-2%1T00:00:00Z").arg(random.bounded(5)),
                                   seconds, QStringLiteral("2026-11-25T0%1:00:00Z").arg(random.bounded(9)));
        }
        model.setItems(list);
        for (const std::shared_ptr<Told> &shelf : std::as_const(told)) {
            QCOMPARE(shelf->rebuilds(), 0);
            // Not even a hinted re-sort: that keeps the cards but swaps what they show.
            QCOMPARE(shelf->layouts, 0);
        }
        for (const std::shared_ptr<Mirror> &mirror : std::as_const(mirrors)) {
            QVERIFY2(mirror->matches(), "a shelf following the signals would show something else");
        }
    }
}

void ModelTests::libraryEndsExactlyLikeAFreshModel() {
    // After any run of lists, the model and every shelf must hold what a model that was given
    // only the last list holds, in the same order. That is what replacing everything used to give.
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    model.setBaseUrl(QStringLiteral("http://127.0.0.1:44391"));
    QRandomGenerator random(31337);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    int extra = 0;
    for (int round = 0; round < 300; ++round) {
        const int changes = 1 + static_cast<int>(random.bounded(4));
        for (int c = 0; c < changes; ++c) {
            const int what = static_cast<int>(random.bounded(6));
            const int at = list.isEmpty() ? 0 : static_cast<int>(random.bounded(list.size()));
            if (what == 0 && list.size() > 3) {
                list.removeAt(at);
            } else if (what == 1 || list.size() < 4) {
                const int number = extra++;
                list.insert(at, libraryItem(QStringLiteral("extra-%1").arg(number),
                                            QStringList{"movie", "series", "anime"}.at(random.bounded(3)),
                                            QStringLiteral("Extra %1").arg(number), 2000 + static_cast<int>(random.bounded(4)),
                                            QStringLiteral("2026-11-1%1T10:00:00Z").arg(random.bounded(4))));
            } else if (what == 2) {
                list.move(at, static_cast<int>(random.bounded(list.size())));
            } else if (what == 3) {
                std::shuffle(list.begin(), list.end(), random);
            } else {
                const QVariantMap item = list.at(at).toMap();
                // Sometimes a new title, so items come into and drop out of a search.
                const QString title = what == 5 ? QStringList{"Title 1", "Extra 2", "Another"}.at(random.bounded(3))
                                                      + QStringLiteral(" %1").arg(random.bounded(30))
                                                : item.value("title").toString();
                list[at] = libraryItem(item.value("id").toString(), item.value("type").toString(), title,
                                       2000 + static_cast<int>(random.bounded(4)),
                                       QStringLiteral("2026-11-1%1T10:00:00Z").arg(random.bounded(4)),
                                       random.bounded(2) ? 0.0 : 300.0 * (1 + random.bounded(5)),
                                       QStringLiteral("2026-11-20T0%1:00:00Z").arg(random.bounded(4)));
            }
        }
        if (round % 40 == 17) {
            model.setSortMode(QStringList{"recent", "title", "year"}.at(random.bounded(3)));
        }
        if (round % 25 == 9) {
            model.setSearchQuery(QStringList{"", "Title 1", "extra", "2"}.at(random.bounded(4)));
            model.setFilterMode(QStringList{"all", "movies", "series", "anime", "continue"}.at(random.bounded(5)));
        }
        model.setItems(list);

        LibraryModel fresh;
        fresh.setBaseUrl(QStringLiteral("http://127.0.0.1:44391"));
        fresh.setSortMode(model.sortMode());
        fresh.setSearchQuery(model.searchQuery());
        fresh.setFilterMode(model.filterMode());
        fresh.setItems(list);
        QCOMPARE(model.count(), fresh.count());
        QCOMPARE(contentsOf(&model), contentsOf(&fresh));
        for (int i = 0; i < model.count(); ++i) {
            QCOMPARE(model.get(i), fresh.get(i));
        }
        const QList<QAbstractItemModel *> shelves = shelvesOf(model);
        const QList<QAbstractItemModel *> freshShelves = shelvesOf(fresh);
        for (int s = 0; s < shelves.size(); ++s) {
            QVERIFY2(idsOf(shelves.at(s)) == idsOf(freshShelves.at(s)),
                     qPrintable(QStringLiteral("shelf %1 differs in round %2").arg(s).arg(round)));
            QCOMPARE(contentsOf(shelves.at(s)), contentsOf(freshShelves.at(s)));
        }
    }
}

void ModelTests::libraryFallsBackToAResetWhenIdsCannotTellItemsApart() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    Told told(&model);

    QVariantList doubled = list;
    doubled.append(list.at(2));  // the same id twice
    model.setItems(doubled);
    QCOMPARE(told.resets, 1);
    QCOMPARE(model.count(), 25);

    model.setItems(doubled);  // still cannot be matched
    QCOMPARE(told.resets, 2);

    QVariantList nameless = list;
    nameless[4] = libraryItem(QString(), "movie", "No id", 2001, "2026-11-10T10:00:00Z");
    model.setItems(nameless);
    QCOMPARE(told.resets, 3);

    model.setItems(list);  // the old rows had no usable ids
    QCOMPARE(told.resets, 4);
    model.setItems(list);
    QCOMPARE(told.resets, 4);

    // Entries that are not objects are left out, as before.
    QVariantList mixed = list;
    mixed.insert(1, QVariant(3));
    mixed.append(QVariantMap());
    model.setItems(mixed);
    QCOMPARE(told.resets, 4);
    QCOMPARE(model.count(), 24);
}

void ModelTests::libraryCountChangedFiresAfterEveryList() {
    // Home reads its first item again whenever the count signal fires, so it has to fire after
    // every list, whether or not the number of items changed.
    LibraryModel model;
    QSignalSpy counts(&model, &LibraryModel::countChanged);
    QVariantList list = sampleLibrary();
    model.setItems(list);
    QCOMPARE(counts.size(), 1);
    model.setItems(list);
    QCOMPARE(counts.size(), 2);
    list[0] = libraryItem("item-0", "movie", "Renamed", 2000, "2026-11-10T10:00:00Z");
    model.setItems(list);
    QCOMPARE(counts.size(), 3);
    QCOMPARE(model.get(0).value(QStringLiteral("title")).toString(), QStringLiteral("Renamed"));
    model.setItems({});
    QCOMPARE(counts.size(), 4);
}

void ModelTests::libraryTakesInAListHandedOverWhileItIsBusy() {
    LibraryModel model;
    QAbstractItemModelTester tester(&model, QAbstractItemModelTester::FailureReportingMode::QtTest);
    Mirror mirror(&model);
    QVariantList first = sampleLibrary();
    model.setItems(first);

    QVariantList second = first;
    second[3] = libraryItem("item-3", "movie", "Second", 2003, "2026-11-13T10:00:00Z");
    second.removeAt(8);
    QVariantList third = first;
    third[5] = libraryItem("item-5", "anime", "Third", 2000, "2026-11-11T10:00:00Z", 700.0, "2026-11-25T10:00:00Z");
    third.prepend(libraryItem("late", "movie", "Late arrival", 2026, "2026-11-25T12:00:00Z"));

    // Something hands in a newer list from inside a signal of the one being taken in.
    bool once = true;
    connect(&model, &QAbstractItemModel::dataChanged, this, [&model, &once, third] {
        if (once) {
            once = false;
            model.setItems(third);
        }
    });
    QSignalSpy counts(&model, &LibraryModel::countChanged);
    model.setItems(second);

    QVERIFY(!once);
    LibraryModel fresh;
    fresh.setItems(third);
    QCOMPARE(contentsOf(&model), contentsOf(&fresh));
    QVERIFY(mirror.matches());
    QCOMPARE(counts.size(), 2);   // one per list taken in
    const QList<QAbstractItemModel *> shelves = shelvesOf(model);
    const QList<QAbstractItemModel *> freshShelves = shelvesOf(fresh);
    for (int i = 0; i < shelves.size(); ++i) {
        QCOMPARE(idsOf(shelves.at(i)), idsOf(freshShelves.at(i)));
    }
}

void ModelTests::libraryWorstCaseStaysQuick() {
    // The server sends at most 200 items. The two most a fetch can ask for: every item in a new
    // place in the server's order, and every item staying where it is but changing its place on
    // the shelves (each is then taken out and put back).
    QVariantList list;
    for (int i = 0; i < 200; ++i) {
        list.append(libraryItem(QStringLiteral("item-%1").arg(i), QStringList{"movie", "series", "anime"}.at(i % 3),
                                QStringLiteral("Title %1").arg(i), 1990 + (i % 30),
                                QStringLiteral("2026-10-01T%1:%2:00Z").arg(i / 60, 2, 10, QLatin1Char('0')).arg(i % 60, 2, 10, QLatin1Char('0')),
                                500.0, QStringLiteral("2026-11-20T00:00:00Z")));
    }
    LibraryModel model;
    model.setItems(list);
    QElapsedTimer timer;

    QVariantList reversed;
    for (int i = list.size() - 1; i >= 0; --i) {
        QVariantMap item = list.at(i).toMap();
        item.insert(QStringLiteral("title"), item.value("title").toString() + QStringLiteral(" (new)"));
        reversed.append(item);
    }
    timer.start();
    model.setItems(reversed);
    const qint64 reversedMs = timer.elapsed();
    QCOMPARE(model.get(0).value(QStringLiteral("mediaId")).toString(), QStringLiteral("item-199"));

    timer.restart();
    model.setItems(reversed);
    const qint64 unchangedMs = timer.elapsed();

    // Same order, but each item's update time now sorts the other way round.
    QVariantList resorted;
    for (int i = 0; i < reversed.size(); ++i) {
        QVariantMap item = reversed.at(i).toMap();
        item.insert(QStringLiteral("updated_at"),
                    QStringLiteral("2026-11-01T%1:%2:00Z").arg(i / 60, 2, 10, QLatin1Char('0')).arg(i % 60, 2, 10, QLatin1Char('0')));
        resorted.append(item);
    }
    Told told(&model);
    timer.restart();
    model.setItems(resorted);
    const qint64 resortedMs = timer.elapsed();
    QVERIFY2(told.removed > 150, "expected nearly every item to be taken out and put back");
    QCOMPARE(told.rebuilds(), 0);
    LibraryModel fresh;
    fresh.setItems(resorted);
    QCOMPARE(idsOf(model.allModel()), idsOf(fresh.allModel()));

    qInfo("200 items: every item moved and renamed %lld ms, every item re-placed on its shelves %lld ms, fetched again unchanged %lld ms",
          static_cast<long long>(reversedMs), static_cast<long long>(resortedMs), static_cast<long long>(unchangedMs));
    // Loose limits: they are here to catch work that grows with the square of the list, not to
    // time a busy machine.
    QVERIFY2(reversedMs < 2000, "a full reorder of 200 items took too long");
    QVERIFY2(resortedMs < 2000, "re-placing 200 items took too long");
    QVERIFY2(unchangedMs < 500, "an unchanged list of 200 items took too long");
}

QTEST_GUILESS_MAIN(ModelTests)

#include "ModelTests.moc"
