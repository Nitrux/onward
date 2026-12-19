/*
 * SPDX-License-Identifier: BSD-3-Clause
 * Copyright 2026 Nitrux Latinoamericana S.C.
 */

#include "wirelesscontroller.h"
#include "screenlockcontroller.h"
#include "appearancecontroller.h"

#include <QApplication>
#include <QDate>
#include <QDebug>
#include <QDir>
#include <QFile>
#include <QFileInfo>
#include <QProcess>
#include <QStandardPaths>
#include <cstdlib>
#include <QIcon>
#include <QQmlApplicationEngine>
#include <QQmlContext>
#include <QSurfaceFormat>
#include <QUrl>

#include <KAboutData>
#include <KLocalizedQmlContext>
#include <KLocalizedString>
#include <MauiKit4/Core/mauiapp.h>

class LoginService : public QObject
{
    Q_OBJECT
    const QString directory = QStandardPaths::writableLocation(QStandardPaths::GenericConfigLocation) + QStringLiteral("/rc");
public:
    Q_INVOKABLE bool enabled() const
    {
        return QFileInfo::exists(directory + QStringLiteral("/runlevels/desktop/onward"));
    }

    Q_INVOKABLE bool setEnabled(bool enable)
    {
        const auto status = QProcess::execute(QStringLiteral("rc-update"),
            {QStringLiteral("-U"), enable ? QStringLiteral("add") : QStringLiteral("del"),
             QStringLiteral("onward"), QStringLiteral("desktop")});
        return status == 0 && enabled() == enable;
    }
};

static bool isLiveSession()
{
    QFile commandLine(QStringLiteral("/proc/cmdline"));
    if (commandLine.open(QIODevice::ReadOnly)
        && commandLine.readAll().simplified().split(' ').contains(QByteArrayLiteral("boot=casper")))
        return true;

    const QStringList directories {
        QStringLiteral("/cdrom/casper"),
        QStringLiteral("/run/live/medium/casper"),
        QStringLiteral("/run/initramfs/live/casper")
    };
    for (const QString &directory : directories) {
        const QDir dir(directory);
        if (!dir.entryList({QStringLiteral("*.squashfs"), QStringLiteral("*.dwarfs")},
                           QDir::Files).isEmpty())
            return true;
    }
    return false;
}

class InstallerLauncher : public QObject
{
    Q_OBJECT
public:
    Q_INVOKABLE void launch()
    {
        if (!isLiveSession())
            return;
        const QString executable = QStandardPaths::findExecutable(QStringLiteral("squiddy"));
        if (executable.isEmpty() || !QProcess::startDetached(executable, QStringList{}))
            qWarning() << "Could not launch the Nitrux installer";
    }
};

class SecureBootController : public QObject
{
    Q_OBJECT
    Q_PROPERTY(QString status READ status CONSTANT)
public:
    QString status() const
    {
        if (!QFileInfo::exists(QStringLiteral("/sys/firmware/efi")))
            return QStringLiteral("disabled");

        // efivarfs stores four bytes of attributes before the variable value.
        QFile variable(QStringLiteral("/sys/firmware/efi/efivars/SecureBoot-8be4df61-93ca-11d2-aa0d-00e098032b8c"));
        if (!variable.open(QIODevice::ReadOnly))
            return QStringLiteral("unknown");

        const QByteArray data = variable.read(5);
        if (data.size() != 5 || (data.at(4) != 0 && data.at(4) != 1))
            return QStringLiteral("unknown");

        return data.at(4) == 1 ? QStringLiteral("enabled") : QStringLiteral("disabled");
    }

    Q_INVOKABLE bool launch() const
    {
        const QString executable = QStandardPaths::findExecutable(QStringLiteral("sbman"));
        return !executable.isEmpty() && QProcess::startDetached(executable, QStringList{});
    }
};

static QString distributionRelease()
{
    QFile file(QStringLiteral("/etc/lsb-release"));
    if (!file.open(QIODevice::ReadOnly | QIODevice::Text))
        return {};

    while (!file.atEnd()) {
        const QByteArray line = file.readLine().trimmed();
        const auto separator = line.indexOf('=');
        if (separator < 0 || line.left(separator).trimmed() != "DISTRIB_RELEASE")
            continue;

        QByteArray value = line.mid(separator + 1).trimmed();
        if (value.size() >= 2 && (value.front() == '"' || value.front() == '\'') && value.back() == value.front())
            value = value.mid(1, value.size() - 2);
        return QString::fromUtf8(value).trimmed();
    }
    return {};
}

int main(int argc, char *argv[])
{
    QSurfaceFormat format;
    format.setAlphaBufferSize(8);
    QSurfaceFormat::setDefaultFormat(format);

    QApplication application(argc, argv);
    application.setApplicationName(QStringLiteral("onward"));
    application.setApplicationDisplayName(QStringLiteral("Onward"));
    application.setApplicationVersion(QStringLiteral("0.0.1"));
    application.setDesktopFileName(QStringLiteral("org.nitrux.onward"));
    application.setOrganizationName(QStringLiteral("Nitrux"));
    application.setOrganizationDomain(QStringLiteral("nxos.org"));
    application.setWindowIcon(QIcon::fromTheme(QStringLiteral("onward")));

    KLocalizedString::setApplicationDomain(QByteArrayLiteral("onward"));

    KAboutData about(QStringLiteral("onward"),
                     i18n("Onward"),
                     QStringLiteral("0.0.1"),
                     i18n("A guide to using Nitrux."),
                     KAboutLicense::BSD_3_Clause,
                     i18n("© %1 Made by Nitrux | Built with MauiKit", QString::number(QDate::currentDate().year())));
    about.addAuthor(QStringLiteral("Uri Herrera"), i18n("Developer"), QStringLiteral("uri_herrera@nxos.org"));
    about.setHomepage(QStringLiteral("https://nxos.org/documentation/"));
    about.setProductName(QByteArrayLiteral("nitrux/onward"));
    about.setBugAddress(QByteArrayLiteral("https://github.com/Nitrux/onward/issues"));
    about.setProgramLogo(application.windowIcon());
    about.setDesktopFileName(QStringLiteral("org.nitrux.onward"));
    about.setOrganizationDomain(QByteArrayLiteral("org.nitrux.onward"));
    KAboutData::setApplicationData(about);

    MauiApp::instance()->setIconName(QStringLiteral("onward"));

    LoginService loginService;
    InstallerLauncher installerLauncher;
    SecureBootController secureBootController;
    WirelessController wirelessController;
    ScreenLockController screenLockController;
    AppearanceController appearanceController;
    QQmlApplicationEngine engine;
    engine.rootContext()->setContextProperty(QStringLiteral("liveSession"), isLiveSession());
    engine.rootContext()->setContextProperty(QStringLiteral("distributionRelease"), distributionRelease());
    engine.rootContext()->setContextProperty(QStringLiteral("loginService"), &loginService);
    engine.rootContext()->setContextProperty(QStringLiteral("installerLauncher"), &installerLauncher);
    engine.rootContext()->setContextProperty(QStringLiteral("secureBootController"), &secureBootController);
    engine.rootContext()->setContextProperty(QStringLiteral("wirelessController"), &wirelessController);
    engine.rootContext()->setContextProperty(QStringLiteral("screenLockController"), &screenLockController);
    engine.rootContext()->setContextProperty(QStringLiteral("appearanceController"), &appearanceController);
    engine.rootContext()->setContextObject(new KLocalizedQmlContext(&engine));
    engine.load(QUrl(QStringLiteral("qrc:/org/nitrux/onward/main.qml")));

    if (engine.rootObjects().isEmpty())
        return EXIT_FAILURE;

    return application.exec();
}

#include "main.moc"
