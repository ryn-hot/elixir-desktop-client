#pragma once

#include <QAbstractListModel>
#include <QHash>
#include <QList>
#include <QStringList>
#include <QVariantList>
#include <QVariantMap>

#include <functional>

// A list model for screens whose rows have an identity. Give it the whole list again after every
// refresh: it compares the new list with the old one by key and tells the view only what changed,
// so rows that are still there keep their item on screen, the view keeps its scroll position and
// nothing flickers. A plain list handed to a Repeater or a ListView rebuilds every row instead.
//
// From QML:
//
//     KeyedListModel { id: rows; keyFields: ["id"]; fields: ["id", "title", "status"] }
//     Connections { target: apiClient; function onThingsChanged() { rows.setItems(apiClient.things) } }
//     ListView { model: rows; delegate: Label { required property string title; text: title } }
//
// Every field in `fields` is a role, so a delegate reads it by name. The whole row is also there
// as `modelData`, so a delegate written for a plain list (`modelData.title`) works unchanged.
//
// A handler may change the model while a new list is still being taken in (a row that removes
// itself when its status turns "done", say). Such a change is held back and carried out as soon
// as the list is in, in the order it was asked for.
class KeyedListModel : public QAbstractListModel {
    Q_OBJECT
    // The fields that identify a row. The first one that is not empty is the row's key. A key
    // must be unique in the list.
    Q_PROPERTY(QStringList keyFields READ keyFields WRITE setKeyFields NOTIFY keyFieldsChanged)
    // The fields delegates can read by name. Leave empty to take them from the first list that
    // arrives; a later list that brings a new field then widens them with one reset.
    Q_PROPERTY(QStringList fields READ fields WRITE setFields NOTIFY fieldsChanged)
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    // False when the last list had a row without a key or two rows with the same key. The rows
    // are still shown, but each new list then replaces them all.
    Q_PROPERTY(bool keyed READ keyed NOTIFY keyedChanged)

public:
    enum Roles { RowRole = Qt::UserRole + 1, FirstFieldRole };

    explicit KeyedListModel(QObject *parent = nullptr);

    int rowCount(const QModelIndex &parent = QModelIndex()) const override;
    QVariant data(const QModelIndex &index, int role = Qt::DisplayRole) const override;
    QHash<int, QByteArray> roleNames() const override;

    QStringList keyFields() const;
    void setKeyFields(const QStringList &value);

    QStringList fields() const;
    void setFields(const QStringList &value);

    int count() const;
    bool keyed() const;

    // Replaces the list. Rows are matched to the old ones by key.
    Q_INVOKABLE void setItems(const QVariantList &items);
    Q_INVOKABLE void clear();

    Q_INVOKABLE QVariantMap get(int row) const;
    Q_INVOKABLE QString keyAt(int row) const;
    Q_INVOKABLE int indexOfKey(const QString &key) const;
    Q_INVOKABLE QVariantList toList() const;

    // Adds the row at the end, or replaces the row that has the same key. Returns false when the
    // row has no key.
    Q_INVOKABLE bool upsert(const QVariantMap &item);
    // Changes some fields of the row with this key and leaves its other fields alone. Returns
    // false when there is no such row or the change would alter the row's key.
    Q_INVOKABLE bool patch(const QString &key, const QVariantMap &changes);
    // Removes the row with this key. Returns false when there is no such row.
    Q_INVOKABLE bool removeKey(const QString &key);

signals:
    void keyFieldsChanged();
    void fieldsChanged();
    void countChanged();
    void keyedChanged();

private:
    void applyItems(const QVariantList &items);
    bool later(std::function<void()> change);
    QString keyOf(const QVariantMap &row) const;
    QList<int> changedRoles(const QVariantMap &before, const QVariantMap &after) const;
    bool widenFieldsFor(const QList<QVariantMap> &rows);
    void replaceAll(const QList<QVariantMap> &rows, const QStringList &keys, bool keyed);
    void replaceRow(int row, const QVariantMap &next);
    void setKeyed(bool value);

    QList<QVariantMap> m_rows;
    QStringList m_keys;
    QStringList m_keyFields{QStringLiteral("id")};
    QStringList m_fields;
    bool m_fieldsDeclared = false;
    bool m_keyed = true;
    bool m_applying = false;
    QList<std::function<void()>> m_heldBack;
};
