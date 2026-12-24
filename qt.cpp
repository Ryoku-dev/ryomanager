#include <QClipboard>
#include <QDBusConnection>
#include <QDBusError>
#include <QDBusMessage>
#include <QFileInfo>
#include <QFileSystemWatcher>
#include <QGuiApplication>
#include <QIcon>
#include <QJsonDocument>
#include <QJsonObject>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QQuickWindow>
#include <QSurfaceFormat>
#include <QStandardPaths>
#include <QTimer>
#include <mutex>

extern "C" void goStartup();
extern "C" void goCall(int, char *, char *);

class Bridge : public QObject {
    Q_OBJECT
    Q_PROPERTY(bool showGloss READ showGloss NOTIFY appearanceChanged)
    Q_CLASSINFO("D-Bus Interface", "dev.ryoku.ryomanager")
public:
    QQuickWindow *window = nullptr;
    bool showGloss() const {
        QFile shell(QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/ryoku/shell.json");
        if (!shell.open(QFile::ReadOnly))
            return true;
        return QJsonDocument::fromJson(shell.readAll()).object().value("showJapaneseGloss").toBool(true);
    }

    Q_INVOKABLE void call(int id, const QString &method, const QString &arguments) {
        goCall(id, method.toUtf8().data(), arguments.toUtf8().data());
    }
    Q_INVOKABLE void copy(const QString &text) {
        QGuiApplication::clipboard()->setText(text);
    }
    Q_INVOKABLE QString localPath(const QUrl &url) {
        return url.toLocalFile();
    }
public slots:
    // This is the only method exported on the session bus.
    Q_SCRIPTABLE void openPage(const QString &page) {
        if (!window)
            return;
        if (!page.isEmpty())
            emit navigate(page);
        if (window->visibility() == QWindow::Minimized)
            window->showNormal();
        window->raise();
        window->requestActivate();
    }
signals:
    void navigate(const QString &page);
    void response(int id, const QString &data, const QString &problem);
    void backendEvent(const QString &name, const QString &data);
    void appearanceChanged();
};

// Go workers may finish during shutdown. Queue copies on the UI thread,
// letting Qt discard undelivered calls when their receiver is destroyed.
static std::mutex receiverLock;
static Bridge *receiver = nullptr;

extern "C" void postReply(int id, char *json, char *error) {
    std::lock_guard lock(receiverLock);
    if (auto *target = receiver) {
        QMetaObject::invokeMethod(target, [target, id, data = QString::fromUtf8(json),
                                           message = QString::fromUtf8(error)] {
            emit target->response(id, data, message);
        }, Qt::QueuedConnection);
    }
}

extern "C" void postEvent(char *name, char *json) {
    std::lock_guard lock(receiverLock);
    if (auto *target = receiver) {
        QMetaObject::invokeMethod(target, [target, key = QString::fromUtf8(name),
                                           data = QString::fromUtf8(json)] {
            emit target->backendEvent(key, data);
        }, Qt::QueuedConnection);
    }
}

extern "C" int runQt(char *initialPage, char *translations) {
    int argc = 1;
    char name[] = "ryomanager";
    char *argv[] = {name, nullptr};
    qputenv("QML_XHR_ALLOW_FILE_READ", "1"); // Lithic reads local Ryoku preferences.
    // Without a depth, Qt can take a 16-bit surface, which tints and bands close tones.
    auto format = QSurfaceFormat::defaultFormat();
    format.setRedBufferSize(8);
    format.setGreenBufferSize(8);
    format.setBlueBufferSize(8);
    QSurfaceFormat::setDefaultFormat(format);
    QGuiApplication app(argc, argv);
    app.setApplicationDisplayName("RyoManager");
    app.setDesktopFileName("ryomanager");
    app.setWindowIcon(QIcon::fromTheme("ryomanager", QIcon(":/appicon.png")));

    const auto page = QString::fromUtf8(initialPage);
    const QString service = "dev.ryoku.ryomanager";
    const QString path = "/Manager";
    Bridge bridge;
    auto bus = QDBusConnection::sessionBus();
    if (bus.isConnected()) {
        bus.registerObject(path, &bridge, QDBusConnection::ExportScriptableSlots);
        if (!bus.registerService(service)) {
            auto msg = QDBusMessage::createMethodCall(service, path, service, "openPage");
            msg << page;
            // The bus queues the request even if the first window is still
            // loading. A slow reply must never start a second recorder.
            const auto reply = bus.call(msg, QDBus::Block, 250);
            if (reply.type() == QDBusMessage::ReplyMessage ||
                QDBusError(reply).type() == QDBusError::NoReply)
                return 0;
            // Only take over if the previous owner exited during the handoff.
            if (!bus.registerService(service)) {
                qWarning() << "Cannot activate RyoManager:" << reply.errorMessage();
                return 1;
            }
        }
    }

    // Do not force the software renderer: its Shape path paints unclipped
    // over the page header once a row scrolls out of a clipped Flickable
    // (issue #8). QT_QUICK_BACKEND=software remains the opt-in.

    QFileSystemWatcher watcher;
    QTimer debounce;
    debounce.setSingleShot(true);
    const auto config = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + "/ryoku";
    const auto cache = QStandardPaths::writableLocation(QStandardPaths::GenericCacheLocation) + "/ryoku";
    const QStringList watched{config, cache, config + "/shell.json", config + "/theme.json",
                              config + "/matugen.json", cache + "/colors.json"};
    auto watch = [&] {
        for (const auto &file : watched)
            if (QFileInfo::exists(file) && !watcher.files().contains(file) && !watcher.directories().contains(file))
                watcher.addPath(file);
    };
    watch();
    QObject::connect(&watcher, &QFileSystemWatcher::directoryChanged, [&] { debounce.start(200); });
    QObject::connect(&watcher, &QFileSystemWatcher::fileChanged, [&] { debounce.start(200); });
    QObject::connect(&debounce, &QTimer::timeout, [&] {
        watch();
        emit bridge.appearanceChanged();
    });

    {
        std::lock_guard lock(receiverLock);
        receiver = &bridge;
    }
    goStartup();
    QQmlApplicationEngine engine;
    engine.addImportPath("qrc:/vendor/qml");
    engine.rootContext()->setContextProperty("nativeBridge", &bridge);
    engine.rootContext()->setContextProperty("initialPage", page);
    engine.rootContext()->setContextProperty("translations", QString::fromUtf8(translations));
    engine.load(QUrl("qrc:/Main.qml"));
    if (!engine.rootObjects().isEmpty())
        bridge.window = qobject_cast<QQuickWindow *>(engine.rootObjects().first());
    const int status = bridge.window ? app.exec() : 1;
    std::lock_guard lock(receiverLock);
    receiver = nullptr;
    return status;
}

#include "bridge_generated.moc"
