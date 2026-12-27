#include "backend.h"
#include <QClipboard>
#include <QCoreApplication>
#include <QFileInfo>
#include <QGuiApplication>
#include <QJsonDocument>
#include <QKeyEvent>
#include <QStandardPaths>
#include <QTimer>
#include <algorithm>
#include <utility>

static QString program()
{
    const QString here = QCoreApplication::applicationDirPath();
    for (const QString &p : {qEnvironmentVariable("ANYON_CLI"), here + "/anyon", here + "/../../target/release/anyon"})
        if (!p.isEmpty() && QFileInfo(p).isExecutable()) return QFileInfo(p).absoluteFilePath();
    const QString found = QStandardPaths::findExecutable("anyon");
    return found.isEmpty() ? QStringLiteral("anyon") : found;
}

static QList<QJsonObject> objects(const QByteArray &lines)
{
    QList<QJsonObject> all;
    for (const QByteArray &l : lines.split('\n'))
        if (const auto d = QJsonDocument::fromJson(l); d.isObject()) all << d.object();
    return all;
}

QVariant AppModel::data(const QModelIndex &index, int role) const
{
    return role == Qt::UserRole && checkIndex(index, CheckIndexOption::IndexIsValid) ? m_rows[index.row()].toVariantMap() : QVariant();
}

void AppModel::setFilter(const QString &text)
{
    if (text == m_filter) return;
    m_filter = text;
    sync();
    emit filterChanged();
}

void AppModel::setScope(const QString &scope)
{
    if (scope == m_scope) return;
    m_scope = scope;
    sync();
    emit filterChanged();
}

static bool isIn(const QString &scope, const QJsonObject &app)
{
    if (scope == "open") return app["phase"].toString() != "stopped";
    if (scope == "trouble") return !app["problem"].toString().isEmpty() || app["failure"].isObject() || !app["missing"].toArray().isEmpty();
    return true;
}

int AppModel::inScope(const QString &scope) const
{
    return int(std::count_if(m_all.begin(), m_all.end(), [&](const QJsonValue &a) { return isIn(scope, a.toObject()); }));
}

void AppModel::setApps(const QJsonArray &apps)
{
    m_all = apps;
    sync();
    emit countChanged();
    emit stateChanged();
}

void AppModel::sync()
{
    QList<QJsonObject> want;
    for (const auto &a : std::as_const(m_all))
        if (const auto o = a.toObject(); isIn(m_scope, o) && o["name"].toString().contains(m_filter.trimmed(), Qt::CaseInsensitive)) want << o;
    const auto has = [](const QList<QJsonObject> &l, const QJsonValue &id, qsizetype from) {
        for (qsizetype i = from; i < l.size(); ++i) if (l[i]["id"] == id) return i;
        return qsizetype(-1);
    };
    const auto before = m_rows.size();
    for (int i = int(m_rows.size()) - 1; i >= 0; --i)
        if (has(want, m_rows[i]["id"], 0) < 0) { beginRemoveRows({}, i, i); m_rows.removeAt(i); endRemoveRows(); }
    for (int i = 0; i < want.size(); ++i) {
        const int at = int(has(m_rows, want[i]["id"], i));
        if (at < 0) { beginInsertRows({}, i, i); m_rows.insert(i, want[i]); endInsertRows(); continue; }
        if (at != i) { beginMoveRows({}, at, at, {}, i); m_rows.move(at, i); endMoveRows(); }
        if (m_rows[i] != want[i]) { m_rows[i] = want[i]; emit dataChanged(index(i), index(i)); }
    }
    if (before != m_rows.size()) emit countChanged();
}

QVariantMap AppModel::byId(const QString &id) const
{
    for (const auto &a : m_all) if (a.toObject()["id"].toString() == id) return a.toObject().toVariantMap();
    return {};
}

int AppModel::rowOf(const QString &id) const
{
    for (int i = 0; i < m_rows.size(); ++i) if (m_rows[i]["id"].toString() == id) return i;
    return -1;
}

Backend::Backend(QObject *parent) : QObject(parent)
{
    qApp->installEventFilter(this);
    connect(&m_watch, &QProcess::readyReadStandardOutput, this, [this] {
        while (m_watch.canReadLine())
            if (const auto d = QJsonDocument::fromJson(m_watch.readLine()); d.isObject()) {
                if (const auto o = d.object(); o.contains("apps")) setState(o);
                else emit failed(tr("Your library can't be opened"), o["error"].toString(), o["details"].toString());
            }
    });
    connect(&m_watch, &QProcess::errorOccurred, this, [this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart)
            emit failed(tr("Anyon is not fully installed"), tr("Its program “anyon” is missing. Install Anyon again."), m_watch.errorString());
    });
    connect(&m_watch, &QProcess::finished, this, [this] { if (!m_closing) QTimer::singleShot(2000, this, &Backend::watch); });
}

bool Backend::eventFilter(QObject *object, QEvent *event)
{
    bool now = m_keyboard;
    if (event->type() == QEvent::KeyPress) {
        const int k = static_cast<QKeyEvent *>(event)->key();
        if (k == Qt::Key_Tab || k == Qt::Key_Backtab || (k >= Qt::Key_Left && k <= Qt::Key_Down)) now = true;
    } else if (event->type() == QEvent::MouseMove || event->type() == QEvent::MouseButtonPress) now = false;
    if (now != std::exchange(m_keyboard, now)) emit keyboardChanged();
    return QObject::eventFilter(object, event);
}

Backend::~Backend()
{
    m_closing = true;
    m_watch.closeWriteChannel(); // it ends when we do
    m_watch.waitForFinished(1000);
    if (m_install) { m_install->disconnect(this); m_install->terminate(); m_install->waitForFinished(2000); }
}

void Backend::start() { watch(); }

void Backend::watch() { m_watch.start(program(), {"--json", "watch"}); }

void Backend::setState(const QJsonObject &state)
{
    m_state = state;
    const bool first = !std::exchange(m_ready, true);
    m_apps.setApps(state["apps"].toArray());
    emit stateChanged();
    const auto all = state["apps"].toArray();
    for (const auto &v : all) {
        const auto a = v.toObject();
        const QString id = a["id"].toString();
        const qint64 when = a["failure"].toObject()["when"].toInteger();
        if (std::exchange(m_failures[id], when) != when && when && !first) emit appFailed(id);
    }
    if (first) takeRequests();
}

void Backend::install(const QList<QUrl> &files)
{
    for (const QUrl &f : files) {
        if (f.isLocalFile()) m_queue << f.adjusted(QUrl::StripTrailingSlash);
        else emit failed(tr("That can't be added"), tr("Download the app first, then add the file."), f.toString());
    }
    next();
}

void Backend::next()
{
    if (m_install || m_queue.isEmpty()) { emit installChanged(); return; }
    m_current = m_queue.dequeue();
    m_step = tr("Opening");
    m_cancelled = false;
    auto *p = m_install = new QProcess(this);
    auto finish = [this, p](const QJsonObject &end) {
        if (m_install != p) return;
        m_install = nullptr;
        p->deleteLater();
        if (const auto app = end["installed"].toObject(); !app.isEmpty())
            emit installed(app["id"].toString(), app["name"].toString(), end["problem"].toString());
        else if (!m_cancelled)
            emit failed(tr("%1 wasn't added").arg(m_current.fileName()),
                        end["error"].toString(tr("Installing stopped before it was done.")), end["details"].toString());
        if (m_cancelled) ask({"tidy"}, tr("The unfinished files weren't removed"));
        next();
    };
    connect(p, &QProcess::readyReadStandardOutput, this, [this, p] {
        while (p->canReadLine()) {
            const auto o = QJsonDocument::fromJson(p->readLine()).object();
            if (o.contains("step")) { m_step = o["step"].toString(); emit installChanged(); }
            else p->setProperty("end", o);
        }
    });
    connect(p, &QProcess::finished, this, [p, finish] { finish(p->property("end").toJsonObject()); });
    connect(p, &QProcess::errorOccurred, this, [p, finish](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) finish({{"error", tr("The program “anyon” is missing. Install Anyon again.")}, {"details", p->errorString()}});
    });
    p->start(program(), {"--json", "install", m_current.toLocalFile()});
    emit installChanged();
}

void Backend::cancelInstall()
{
    if (!m_install) return;
    m_cancelled = true;
    m_queue.clear();
    m_install->terminate();
}

void Backend::ask(const QStringList &args, const QString &title, std::function<void(const QJsonObject &)> done)
{
    auto *p = new QProcess(this);
    connect(p, &QProcess::finished, this, [=, this] {
        p->deleteLater();
        const auto all = objects(p->readAllStandardOutput());
        const auto end = all.isEmpty() ? QJsonObject{{"error", tr("Something went wrong.")}, {"details", QString::fromUtf8(p->readAllStandardError())}} : all.last();
        if (end.contains("error")) emit failed(title, end["error"].toString(), end["details"].toString());
        else if (done) done(end);
    });
    connect(p, &QProcess::errorOccurred, this, [=, this](QProcess::ProcessError e) {
        if (e == QProcess::FailedToStart) { p->deleteLater(); emit failed(title, tr("The program “anyon” is missing. Install Anyon again."), p->errorString()); }
    });
    p->start(program(), QStringList{"--json"} + args);
}

void Backend::open(const QString &id)
{
    // A process of its own: the app stays open when this window closes. What happens to it comes back through watch().
    QProcess p;
    p.setProgram(program());
    p.setArguments({"run", "--log", id});
    p.setStandardInputFile(QProcess::nullDevice());
    p.setStandardOutputFile(QProcess::nullDevice());
    p.setStandardErrorFile(QProcess::nullDevice());
    if (!p.startDetached()) emit failed(tr("The app can't be started"), tr("The program “anyon” is missing. Install Anyon again."), p.errorString());
}

void Backend::stop(const QString &id) { ask({"stop", id}, tr("The app didn't stop")); }

void Backend::remove(const QString &id, bool dataToo)
{
    QStringList args{"remove", id};
    if (dataToo) args << "--data";
    ask(args, tr("The app wasn't removed"));
}

void Backend::save(const QString &id, const QString &args, bool hideNvidia)
{
    ask({"set", id, "--args", args, "--hide-nvidia", hideNvidia ? "on" : "off"}, tr("The settings weren't saved"));
}

void Backend::readLog(const QString &id)
{
    ask({"log", id}, tr("The log can't be read"), [this, id](const QJsonObject &o) { emit logRead(id, o["log"].toString()); });
}

void Backend::copy(const QString &text) { QGuiApplication::clipboard()->setText(text); }

void Backend::request(const QStringList &args)
{
    m_requests << args;
    if (m_ready) takeRequests();
}

void Backend::takeRequests()
{
    const auto args = std::exchange(m_requests, {});
    QList<QUrl> files;
    for (qsizetype i = 0; i < args.size(); ++i) {
        if (args[i] == "--show" && i + 1 < args.size()) emit show(args[++i]);
        else files << QUrl::fromLocalFile(args[i]);
    }
    if (!files.isEmpty()) install(files);
}
