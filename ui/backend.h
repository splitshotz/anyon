// The window's link to the manager is the `anyon` program itself, spoken to in JSON. That is the simplest sound choice: no
// binding layer between Rust and C++, the window does exactly what the terminal does, a fault in one cannot take down the
// other, and apps keep running when the window closes because each run is a process of its own.
#pragma once
#include <QAbstractListModel>
#include <QJsonArray>
#include <QJsonObject>
#include <QProcess>
#include <QQueue>
#include <QUrl>
#include <QtQml/qqmlregistration.h>
#include <functional>

// The library, updated in place so that the grid keeps its selection and does not flicker.
class AppModel : public QAbstractListModel {
    Q_OBJECT
    Q_PROPERTY(int count READ count NOTIFY countChanged)
    Q_PROPERTY(int total READ total NOTIFY countChanged)
    Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY filterChanged)
    // Which apps are listed: "" for all, "open", or "trouble" for those that have a problem, failed or lack parts of macOS
    Q_PROPERTY(QString scope READ scope WRITE setScope NOTIFY filterChanged)
    Q_PROPERTY(int open READ open NOTIFY stateChanged)
    Q_PROPERTY(int trouble READ trouble NOTIFY stateChanged)
public:
    using QAbstractListModel::QAbstractListModel;
    int rowCount(const QModelIndex &parent = {}) const override { return parent.isValid() ? 0 : int(m_rows.size()); }
    QVariant data(const QModelIndex &index, int role) const override;
    QHash<int, QByteArray> roleNames() const override { return {{Qt::UserRole, "app"}}; }
    int count() const { return int(m_rows.size()); }
    int total() const { return int(m_all.size()); }
    QString filter() const { return m_filter; }
    void setFilter(const QString &text);
    QString scope() const { return m_scope; }
    void setScope(const QString &scope);
    int open() const { return inScope(QStringLiteral("open")); }
    int trouble() const { return inScope(QStringLiteral("trouble")); }
    void setApps(const QJsonArray &apps);
    Q_INVOKABLE QVariantMap byId(const QString &id) const;
    Q_INVOKABLE int rowOf(const QString &id) const;
signals:
    void countChanged();
    void filterChanged();
    void stateChanged();
private:
    void sync();
    int inScope(const QString &scope) const;
    QJsonArray m_all;
    QList<QJsonObject> m_rows;
    QString m_filter, m_scope;
};

class Backend : public QObject {
    Q_OBJECT
    QML_ELEMENT
    QML_SINGLETON
    Q_PROPERTY(AppModel *apps READ apps CONSTANT)
    Q_PROPERTY(bool ready READ ready NOTIFY stateChanged)
    Q_PROPERTY(bool engine READ engine NOTIFY stateChanged)
    // ANYON_THEME=light or dark, else empty: the desktop decides.
    Q_PROPERTY(QString theme READ theme CONSTANT)
    // The font of the Mac apps, from the engine
    Q_PROPERTY(QUrl font READ font NOTIFY stateChanged)
    Q_PROPERTY(bool nvidia READ nvidia NOTIFY stateChanged)
    Q_PROPERTY(QString installing READ installing NOTIFY installChanged)
    Q_PROPERTY(QString step READ step NOTIFY installChanged)
    Q_PROPERTY(int waiting READ waiting NOTIFY installChanged)
    // Whether the user is on the keyboard: only then is the selected app outlined.
    Q_PROPERTY(bool keyboard MEMBER m_keyboard NOTIFY keyboardChanged)
public:
    explicit Backend(QObject *parent = nullptr);
    ~Backend() override;
    AppModel *apps() { return &m_apps; }
    static QString theme() { return qEnvironmentVariable("ANYON_THEME"); }
    bool ready() const { return m_ready; }
    bool engine() const { return m_state["engine"].toBool(true); }
    QUrl font() const { const QString f = m_state["font"].toString(); return f.isEmpty() ? QUrl() : QUrl::fromLocalFile(f); }
    bool nvidia() const { return m_state["nvidia"].toBool(); }
    QString installing() const { return m_install ? m_current.fileName() : QString(); }
    QString step() const { return m_step; }
    int waiting() const { return int(m_queue.size()); }

    Q_INVOKABLE void install(const QList<QUrl> &files);
    Q_INVOKABLE void cancelInstall();
    Q_INVOKABLE void open(const QString &id);
    Q_INVOKABLE void stop(const QString &id);
    Q_INVOKABLE void remove(const QString &id, bool dataToo);
    Q_INVOKABLE void save(const QString &id, const QString &args, bool hideNvidia);
    Q_INVOKABLE void readLog(const QString &id);
    Q_INVOKABLE void copy(const QString &text);
    // What the program was started with, or a second start handed over: files to install, an app to show.
    void request(const QStringList &args);
    Q_INVOKABLE void start();
signals:
    void stateChanged();
    void installChanged();
    void keyboardChanged();
    void installed(const QString &id, const QString &name, const QString &problem);
    void appFailed(const QString &id);
    void failed(const QString &title, const QString &message, const QString &details);
    void logRead(const QString &id, const QString &text);
    void show(const QString &id);
    void raise();
protected:
    bool eventFilter(QObject *object, QEvent *event) override;
private:
    void watch();
    void takeRequests();
    void setState(const QJsonObject &state);
    void next();
    void ask(const QStringList &args, const QString &title, std::function<void(const QJsonObject &)> done = {});
    AppModel m_apps;
    QJsonObject m_state;
    QProcess m_watch;
    QProcess *m_install = nullptr;
    QQueue<QUrl> m_queue;
    QUrl m_current;
    QString m_step;
    QHash<QString, qint64> m_failures;
    QStringList m_requests;
    bool m_ready = false, m_cancelled = false, m_closing = false, m_keyboard = false;
};
