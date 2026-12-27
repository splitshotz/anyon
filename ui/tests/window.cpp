#include <QDir>
#include <QDragEnterEvent>
#include <QFileInfo>
#include <QGuiApplication>
#include <QMimeData>
#include <QQmlApplicationEngine>
#include <QQuickItem>
#include <QQuickStyle>
#include <QQuickWindow>
#include <QTemporaryDir>
#include <QTest>

// Follow the visual tree: delegates and popups aren't necessarily QObject children of the window.
static QQuickItem *findText(QQuickItem *item, const QString &text)
{
    if (!item->isVisible() || !item->isEnabled() || !item->opacity()) return nullptr;
    if (item->property("text").toString() == text && item->width() > 0 && item->height() > 0) return item;
    for (auto *child : item->childItems())
        if (auto *match = findText(child, text)) return match;
    return nullptr;
}

class WindowTest : public QObject {
    Q_OBJECT
private slots:
    void installStartRemove()
    {
        const QString cli = QFINDTESTDATA("fake-anyon.py");
        QVERIFY(QFileInfo(cli).isExecutable()); // never let Backend fall back to a real manager
        QVERIFY(qputenv("ANYON_CLI", cli.toUtf8()));

        QQmlApplicationEngine engine;
        engine.loadFromModule("Anyon", "Main");
        auto *window = qobject_cast<QQuickWindow *>(engine.rootObjects().value(0));
        QVERIFY(window);
        QVERIFY(QTest::qWaitForWindowExposed(window));
        auto visible = [window](const QString &text) { return findText(window->contentItem(), text); };
        auto click = [window](QQuickItem *item, Qt::MouseButton button = Qt::LeftButton) {
            QVERIFY(item);
            QTest::mouseClick(window, button, {}, item->mapToScene(item->boundingRect().center()).toPoint());
        };
        QTRY_VERIFY(visible("Add Your First Mac App"));

        const QString bundle = QDir::home().filePath("Test App.app");
        QVERIFY(QDir().mkdir(bundle));
        QMimeData mime;
        mime.setUrls({QUrl::fromLocalFile(bundle)});
#if QT_VERSION >= QT_VERSION_CHECK(6, 12, 0)
        const QPointF center(window->width() / 2, window->height() / 2);
#else
        const QPoint center(window->width() / 2, window->height() / 2);
#endif
        QDragEnterEvent enter(center, Qt::CopyAction, &mime, Qt::LeftButton, {});
        QCoreApplication::sendEvent(window, &enter);
        QVERIFY(enter.isAccepted());
        QDropEvent drop(center, Qt::CopyAction, &mime, Qt::LeftButton, {});
        QCoreApplication::sendEvent(window, &drop);
        QVERIFY(drop.isAccepted());
        QTRY_VERIFY(visible("Test App"));
        QTRY_VERIFY(visible("Test App is ready."));

        click(visible("Test App"));
        QTRY_VERIFY(visible("Running"));

        // The side bar lists what is open and what has a problem
        QTRY_VERIFY(visible("Open Now"));
        click(visible("Needs Attention"));
        QTRY_VERIFY(visible("Nothing needs your attention."));
        QVERIFY(!visible("Test App"));
        click(visible("Open Now"));
        QTRY_VERIFY(visible("Test App"));

        // The user is told what the engine lacks for this app, from the tile and from the menu
        QVERIFY(!visible("Limits"));
        QVERIFY(QDir().mkdir(QDir::home().filePath("limited")));
        QTRY_VERIFY(visible("Limits"));
        if (const QByteArray to = qgetenv("ANYON_TEST_PICTURE"); !to.isEmpty()) QVERIFY(window->grabWindow().save(to));
        click(visible("Limits"));
        QTRY_VERIFY(visible("Test App Runs with Limits"));
        QTRY_VERIFY(visible("OK"));
        click(visible("OK"));
        QTRY_VERIFY(!visible("Test App Runs with Limits"));
        QTest::qWait(400); // the sheet takes the clicks until it has faded
        click(visible("Test App"), Qt::RightButton);
        QTRY_VERIFY(visible("What Doesn't Work"));
        QTest::qWait(100); // the entry is new in this menu, which lays its entries out again
        click(visible("What Doesn't Work"));
        QTRY_VERIFY(visible("Test App Runs with Limits"));
        click(visible("OK"));
        QTRY_VERIFY(!visible("Test App Runs with Limits"));
        QTest::qWait(400);
        click(visible("Needs Attention"));
        QTRY_VERIFY(!visible("Nothing needs your attention."));
        QTRY_VERIFY(visible("Test App"));

        // Settings are saved on the way back, which Escape is too
        click(visible("Test App"), Qt::RightButton);
        QTRY_VERIFY(visible("Settings…"));
        click(visible("Settings…"));
        QTRY_VERIFY(visible("Launch Options"));
        QVERIFY(!visible("Search"));
        QTest::qWait(400);
        click(visible("Launch Options"));
        QTest::keyClick(window, Qt::Key_Tab);
        QTest::keyClick(window, 'v', Qt::NoModifier);
        QTest::keyClick(window, Qt::Key_Escape);
        QTRY_VERIFY(!visible("Launch Options"));
        QTRY_COMPARE(QFileInfo(QDir::home().filePath("args")).size(), 1);
        QTRY_VERIFY(visible("Test App"));

        // In a narrow window the side bar lies over the apps, and goes once a list is chosen
        window->resize(480, 640);
        QTRY_VERIFY(visible("Show Sidebar"));
        QTRY_VERIFY(!visible("Open Now"));
        click(visible("Show Sidebar"));
        QTRY_VERIFY(visible("Open Now"));
        QTest::qWait(400); // it slides in
        click(visible("All Apps"));
        QTRY_VERIFY(!visible("Open Now"));
        QTRY_VERIFY(visible("Test App"));
        window->resize(940, 640);
        QTRY_VERIFY(visible("Open Now"));
        QTest::qWait(400);

        click(visible("Test App"), Qt::RightButton);
        QTRY_VERIFY(visible("Remove…"));
        click(visible("Remove…"));
        QTRY_VERIFY(visible("Remove Test App?"));
        QTRY_VERIFY(visible("Remove App"));
        click(visible("Remove App"));
        QTRY_VERIFY(visible("Add Your First Mac App"));
        QVERIFY(!visible("Test App"));
    }
};

int main(int argc, char **argv)
{
    QTemporaryDir home(QDir::tempPath() + "/anyon-testhome-XXXXXX");
    if (!home.isValid()) return 1;
    qputenv("HOME", home.path().toUtf8());
    qputenv("ANYON_HOME", home.path().toUtf8());
    qputenv("QT_QPA_PLATFORM", "offscreen");
    qputenv("QT_QUICK_BACKEND", "software");
    qputenv("DBUS_SESSION_BUS_ADDRESS", "unix:path=/nonexistent");
    qputenv("PULSE_SERVER", "unix:/nonexistent");
    QGuiApplication app(argc, argv);
    QQuickStyle::setStyle("Basic");
    WindowTest test;
    return QTest::qExec(&test, argc, argv);
}

#include "window.moc"
