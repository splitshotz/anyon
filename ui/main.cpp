#include "backend.h"
#include <QCryptographicHash>
#include <QDir>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QLocalServer>
#include <QLocalSocket>
#include <QQmlApplicationEngine>
#include <QQuickStyle>
#include <QQuickWindow>

int main(int argc, char **argv)
{
    QGuiApplication app(argc, argv);
    app.setApplicationName("Anyon");
    app.setDesktopFileName("anyon");
    app.setWindowIcon(QIcon(":/qt/qml/Anyon/anyon.svg"));
    QQuickStyle::setStyle("Basic");
    QQuickWindow::setTextRenderType(QQuickWindow::NativeTextRendering); // sharp at the small sizes of a Mac window

    // One window per library: starting Anyon again brings it forward and hands over what it was asked to do
    QStringList args = app.arguments().mid(1);
    for (QString &a : args) if (a.startsWith("file:")) a = QUrl(a).toLocalFile();
    for (qsizetype i = 0; i < args.size(); ++i) {
        if (args[i] == "--show") ++i;
        else args[i] = QDir::current().absoluteFilePath(args[i]);
    }
    const auto home = (qEnvironmentVariable("ANYON_HOME") + '|' + QDir::homePath()).toUtf8();
    const QString name = "anyon-" + QCryptographicHash::hash(home, QCryptographicHash::Sha256).toHex().left(16);
    QLocalSocket other;
    other.connectToServer(name);
    if (other.waitForConnected(500)) {
        other.write(QJsonDocument(QJsonArray::fromStringList(args)).toJson(QJsonDocument::Compact) + '\n');
        other.waitForBytesWritten(1000);
        other.disconnectFromServer();
        return 0;
    }
    QLocalServer::removeServer(name);
    QLocalServer server;
    server.setSocketOptions(QLocalServer::UserAccessOption);
    server.listen(name);

    QQmlApplicationEngine engine;
    QObject::connect(&engine, &QQmlApplicationEngine::objectCreationFailed, &app, [] { QCoreApplication::exit(1); }, Qt::QueuedConnection);
    auto *backend = engine.singletonInstance<Backend *>("Anyon", "Backend");
    backend->request(args);
    QObject::connect(&server, &QLocalServer::newConnection, backend, [&] {
        while (auto *s = server.nextPendingConnection()) {
            QObject::connect(s, &QLocalSocket::disconnected, s, &QObject::deleteLater);
            const auto read = [s, backend] {
                if (!s->canReadLine()) return;
                backend->request(QJsonDocument::fromJson(s->readLine()).toVariant().toStringList());
                emit backend->raise();
            };
            QObject::connect(s, &QLocalSocket::readyRead, backend, read);
            read();
        }
    });
    engine.loadFromModule("Anyon", "Main");
    return app.exec();
}
