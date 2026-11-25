#include "backend/KeyedListModel.h"

#include "backend/KeyedDiff.h"

#include <QCoreApplication>
#include <QSet>
#include <QtQml/qqml.h>

#include <algorithm>

namespace {

const QString kWholeRow = QStringLiteral("modelData");

// Field names as roles: no empty name, no name twice, and not the name of the whole-row role.
QStringList cleanFields(const QStringList &names) {
    QStringList cleaned;
    for (const QString &name : names) {
        if (!name.isEmpty() && name != kWholeRow && !cleaned.contains(name)) {
            cleaned.append(name);
        }
    }
    return cleaned;
}

// Makes the type known to QML as `KeyedListModel` in the `Elixir` module, in every program this
// file is built into (the app, the preview and the QML tests), as soon as the application object
// exists.
void registerKeyedListModel() {
    qmlRegisterType<KeyedListModel>("Elixir", 1, 0, "KeyedListModel");
}

}  // namespace

Q_COREAPP_STARTUP_FUNCTION(registerKeyedListModel)

KeyedListModel::KeyedListModel(QObject *parent)
    : QAbstractListModel(parent) {}

int KeyedListModel::rowCount(const QModelIndex &parent) const {
    return parent.isValid() ? 0 : static_cast<int>(m_rows.size());
}

QVariant KeyedListModel::data(const QModelIndex &index, int role) const {
    if (!index.isValid() || index.column() != 0 || index.row() < 0 || index.row() >= m_rows.size()) {
        return QVariant();
    }
    const QVariantMap &row = m_rows.at(index.row());
    if (role == RowRole) {
        return row;
    }
    const int field = role - FirstFieldRole;
    if (field >= 0 && field < m_fields.size()) {
        return row.value(m_fields.at(field));
    }
    return QVariant();
}

QHash<int, QByteArray> KeyedListModel::roleNames() const {
    QHash<int, QByteArray> names;
    names.insert(RowRole, kWholeRow.toUtf8());
    for (int i = 0; i < m_fields.size(); ++i) {
        names.insert(FirstFieldRole + i, m_fields.at(i).toUtf8());
    }
    return names;
}

QStringList KeyedListModel::keyFields() const {
    return m_keyFields;
}

void KeyedListModel::setKeyFields(const QStringList &value) {
    if (later([this, value] { setKeyFields(value); })) {
        return;
    }
    QStringList cleaned;
    for (const QString &name : value) {
        if (!name.isEmpty() && !cleaned.contains(name)) {
            cleaned.append(name);
        }
    }
    if (cleaned == m_keyFields) {
        return;
    }
    // Every row's identity changes, so the views have to start again.
    beginResetModel();
    m_keyFields = cleaned;
    for (int row = 0; row < m_rows.size(); ++row) {
        m_keys[row] = keyOf(m_rows.at(row));
    }
    endResetModel();
    emit keyFieldsChanged();
    setKeyed(KeyedDiff::usableKeys(m_keys));
}

QStringList KeyedListModel::fields() const {
    return m_fields;
}

void KeyedListModel::setFields(const QStringList &value) {
    if (later([this, value] { setFields(value); })) {
        return;
    }
    const QStringList cleaned = cleanFields(value);
    if (cleaned == m_fields && m_fieldsDeclared == !cleaned.isEmpty()) {
        return;
    }
    const QStringList before = m_fields;
    // Role names may only change inside a reset.
    beginResetModel();
    m_fields = cleaned;
    m_fieldsDeclared = !cleaned.isEmpty();
    if (!m_fieldsDeclared) {
        widenFieldsFor(m_rows);
    }
    endResetModel();
    if (m_fields != before) {
        emit fieldsChanged();
    }
}

int KeyedListModel::count() const {
    return static_cast<int>(m_rows.size());
}

bool KeyedListModel::keyed() const {
    return m_keyed;
}

// True when a new list is being taken in right now. The change is then kept for afterwards:
// carrying it out at once would move rows under the feet of the steps still to come.
bool KeyedListModel::later(std::function<void()> change) {
    if (!m_applying) {
        return false;
    }
    m_heldBack.append(std::move(change));
    return true;
}

void KeyedListModel::setItems(const QVariantList &items) {
    if (later([this, items] { setItems(items); })) {
        return;
    }
    m_applying = true;
    applyItems(items);
    m_applying = false;
    while (!m_heldBack.isEmpty() && !m_applying) {
        const std::function<void()> change = m_heldBack.takeFirst();
        change();
    }
}

void KeyedListModel::applyItems(const QVariantList &items) {
    QList<QVariantMap> rows;
    QStringList keys;
    rows.reserve(items.size());
    keys.reserve(items.size());
    for (const QVariant &value : items) {
        const QVariantMap row = value.toMap();
        if (row.isEmpty()) {
            continue;  // not an object, so it has no fields to show
        }
        rows.append(row);
        keys.append(keyOf(row));
    }

    const qsizetype countBefore = m_rows.size();
    const bool keyed = KeyedDiff::usableKeys(keys);

    // Without declared fields, a new field name means new role names, and those need a reset.
    QStringList fieldsBefore = m_fields;
    const bool widened = !m_fieldsDeclared && widenFieldsFor(rows);
    const QStringList fieldsAfter = m_fields;
    m_fields = fieldsBefore;

    const KeyedDiff::Plan plan = KeyedDiff::plan(m_keys, keys, KeyedDiff::Reorder::Move);
    if (widened || plan.reset) {
        beginResetModel();
        m_fields = fieldsAfter;
        m_rows = rows;
        m_keys = keys;
        endResetModel();
        if (widened) {
            emit fieldsChanged();
        }
    } else {
        for (const KeyedDiff::Op &op : plan.ops) {
            if (op.kind == KeyedDiff::Op::Remove) {
                beginRemoveRows(QModelIndex(), op.first, op.last);
                m_rows.remove(op.first, op.last - op.first + 1);
                m_keys.remove(op.first, op.last - op.first + 1);
                endRemoveRows();
            } else if (op.kind == KeyedDiff::Op::Move) {
                // Qt names the row the moved one lands in front of, counted before the move.
                const int destination = op.last > op.first ? op.last + 1 : op.last;
                if (!beginMoveRows(QModelIndex(), op.first, op.first, QModelIndex(), destination)) {
                    replaceAll(rows, keys, keyed);
                    if (m_rows.size() != countBefore) {
                        emit countChanged();
                    }
                    return;
                }
                m_rows.move(op.first, op.last);
                m_keys.move(op.first, op.last);
                endMoveRows();
            } else {
                beginInsertRows(QModelIndex(), op.first, op.last);
                for (int row = op.first; row <= op.last; ++row) {
                    m_rows.insert(row, rows.at(row));
                    m_keys.insert(row, keys.at(row));
                }
                endInsertRows();
            }
        }

        // The rows are now in their final places. Take in every new value first, then tell the
        // views which of the rows they already had got new contents, one signal per run of
        // neighbouring rows. A handler therefore always sees the finished list.
        struct Run {
            int first;
            int last;
            QSet<int> roles;
        };
        QList<Run> runs;
        for (int row = 0; row < rows.size(); ++row) {
            if (plan.fresh.at(row) || m_rows.at(row) == rows.at(row)) {
                continue;
            }
            const QList<int> roles = changedRoles(m_rows.at(row), rows.at(row));
            m_rows[row] = rows.at(row);
            if (runs.isEmpty() || runs.constLast().last != row - 1) {
                runs.append({row, row, {}});
            }
            runs.last().last = row;
            for (int role : roles) {
                runs.last().roles.insert(role);
            }
        }
        for (const Run &run : std::as_const(runs)) {
            emit dataChanged(index(run.first), index(run.last), QList<int>(run.roles.cbegin(), run.roles.cend()));
        }
    }

    if (m_rows.size() != countBefore) {
        emit countChanged();
    }
    setKeyed(keyed);
}

void KeyedListModel::clear() {
    if (later([this] { clear(); })) {
        return;
    }
    if (m_rows.isEmpty()) {
        setKeyed(true);
        return;
    }
    beginResetModel();
    m_rows.clear();
    m_keys.clear();
    endResetModel();
    emit countChanged();
    setKeyed(true);
}

QVariantMap KeyedListModel::get(int row) const {
    return row >= 0 && row < m_rows.size() ? m_rows.at(row) : QVariantMap();
}

QString KeyedListModel::keyAt(int row) const {
    return row >= 0 && row < m_keys.size() ? m_keys.at(row) : QString();
}

int KeyedListModel::indexOfKey(const QString &key) const {
    return key.isEmpty() ? -1 : static_cast<int>(m_keys.indexOf(key));
}

QVariantList KeyedListModel::toList() const {
    QVariantList list;
    list.reserve(m_rows.size());
    for (const QVariantMap &row : m_rows) {
        list.append(row);
    }
    return list;
}

bool KeyedListModel::upsert(const QVariantMap &item) {
    const QString key = keyOf(item);
    if (key.isEmpty()) {
        return false;
    }
    if (later([this, item] { upsert(item); })) {
        return true;
    }
    const int row = indexOfKey(key);
    if (row >= 0) {
        replaceRow(row, item);
        return true;
    }
    if (!m_fieldsDeclared) {
        // A new row may bring new field names; setItems knows how to widen the roles.
        QVariantList all = toList();
        all.append(item);
        setItems(all);
        return true;
    }
    const int last = static_cast<int>(m_rows.size());
    beginInsertRows(QModelIndex(), last, last);
    m_rows.append(item);
    m_keys.append(key);
    endInsertRows();
    emit countChanged();
    setKeyed(KeyedDiff::usableKeys(m_keys));
    return true;
}

bool KeyedListModel::patch(const QString &key, const QVariantMap &changes) {
    const int row = indexOfKey(key);
    if (row < 0) {
        return false;
    }
    if (later([this, key, changes] { patch(key, changes); })) {
        return true;
    }
    QVariantMap next = m_rows.at(row);
    for (auto change = changes.cbegin(); change != changes.cend(); ++change) {
        next.insert(change.key(), change.value());
    }
    if (keyOf(next) != key) {
        return false;
    }
    replaceRow(row, next);
    return true;
}

bool KeyedListModel::removeKey(const QString &key) {
    const int row = indexOfKey(key);
    if (row < 0) {
        return false;
    }
    if (later([this, key] { removeKey(key); })) {
        return true;
    }
    beginRemoveRows(QModelIndex(), row, row);
    m_rows.removeAt(row);
    m_keys.removeAt(row);
    endRemoveRows();
    emit countChanged();
    setKeyed(KeyedDiff::usableKeys(m_keys));
    return true;
}

QString KeyedListModel::keyOf(const QVariantMap &row) const {
    for (const QString &field : m_keyFields) {
        const QVariant value = row.value(field);
        if (!value.isValid() || value.isNull()) {
            continue;
        }
        const QString key = value.toString();
        if (!key.isEmpty()) {
            return key;
        }
    }
    return QString();
}

QList<int> KeyedListModel::changedRoles(const QVariantMap &before, const QVariantMap &after) const {
    QList<int> roles{RowRole};
    for (int i = 0; i < m_fields.size(); ++i) {
        if (before.value(m_fields.at(i)) != after.value(m_fields.at(i))) {
            roles.append(FirstFieldRole + i);
        }
    }
    return roles;
}

// Adds the field names of `rows` that are not known yet. True when it added any.
bool KeyedListModel::widenFieldsFor(const QList<QVariantMap> &rows) {
    QSet<QString> known(m_fields.cbegin(), m_fields.cend());
    QStringList extra;
    for (const QVariantMap &row : rows) {
        for (auto field = row.cbegin(); field != row.cend(); ++field) {
            if (field.key().isEmpty() || field.key() == kWholeRow || known.contains(field.key())) {
                continue;
            }
            known.insert(field.key());
            extra.append(field.key());
        }
    }
    if (extra.isEmpty()) {
        return false;
    }
    std::sort(extra.begin(), extra.end());
    m_fields += extra;
    return true;
}

void KeyedListModel::replaceAll(const QList<QVariantMap> &rows, const QStringList &keys, bool keyed) {
    beginResetModel();
    m_rows = rows;
    m_keys = keys;
    endResetModel();
    setKeyed(keyed);
}

void KeyedListModel::replaceRow(int row, const QVariantMap &next) {
    if (m_rows.at(row) == next) {
        return;
    }
    if (!m_fieldsDeclared) {
        QStringList fieldsBefore = m_fields;
        const bool widened = widenFieldsFor({next});
        m_fields = fieldsBefore;
        if (widened) {
            QVariantList all = toList();
            all[row] = next;
            setItems(all);
            return;
        }
    }
    const QList<int> roles = changedRoles(m_rows.at(row), next);
    m_rows[row] = next;
    emit dataChanged(index(row), index(row), roles);
}

void KeyedListModel::setKeyed(bool value) {
    if (m_keyed == value) {
        return;
    }
    m_keyed = value;
    emit keyedChanged();
}
