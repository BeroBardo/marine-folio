#include "fileops.h"

#include <QCryptographicHash>
#include <QDateTime>
#include <QDirIterator>
#include <QFile>
#include <QFileInfo>
#include <QMimeDatabase>
#include <QPointer>
#include <QtConcurrent>
#include <grp.h>
#include <pwd.h>
#include <sys/stat.h>
#include <unistd.h>

// Properties, measuring, checksums and permissions: what Dolphin's
// Properties dialog shows. Nothing here runs unless the dialog is open.

QVariantMap FileOps::properties(const QString &path) const {
    QVariantMap map;
    const QFileInfo info(path);
    struct stat st;
    if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
        return map;
    const QMimeDatabase db;
    const QMimeType mime = info.isSymLink() && !info.exists() ? db.mimeTypeForName("inode/symlink")
                                                              : db.mimeTypeForFile(info, QMimeDatabase::MatchDefault);
    const passwd *owner = ::getpwuid(st.st_uid);
    const group *grp = ::getgrgid(st.st_gid);
    map["name"] = info.fileName().isEmpty() ? path : info.fileName();
    map["path"] = info.absoluteFilePath();
    map["folder"] = info.absolutePath();
    map["mime"] = mime.name();
    map["typeName"] = mime.comment();
    map["isDir"] = info.isDir();
    map["isLink"] = info.isSymLink();
    map["linkTarget"] = info.isSymLink() ? info.symLinkTarget().isEmpty() ? QFile::symLinkTarget(path) : info.symLinkTarget() : QString();
    map["size"] = qint64(S_ISREG(st.st_mode) ? st.st_size : 0);
    map["owner"] = owner ? QString::fromLocal8Bit(owner->pw_name) : QString::number(st.st_uid);
    map["group"] = grp ? QString::fromLocal8Bit(grp->gr_name) : QString::number(st.st_gid);
    map["mode"] = int(st.st_mode & 07777);
    map["modified"] = QDateTime::fromSecsSinceEpoch(st.st_mtim.tv_sec);
    map["accessed"] = QDateTime::fromSecsSinceEpoch(st.st_atim.tv_sec);
    map["changed"] = QDateTime::fromSecsSinceEpoch(st.st_ctim.tv_sec);
    map["ownsIt"] = st.st_uid == ::geteuid();
    map["writable"] = ::access(QFile::encodeName(path).constData(), W_OK) == 0;
    return map;
}

void FileOps::measure(const QStringList &paths, int token) {
    QPointer<FileOps> self(this);
    (void)QtConcurrent::run([self, paths, token] {
        qint64 bytes = 0;
        int files = 0, folders = 0;
        const auto add = [&](const QString &path) {
            struct stat st;
            if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
                return;
            if (S_ISDIR(st.st_mode))
                ++folders;
            else {
                ++files;
                bytes += st.st_size;
            }
        };
        for (const QString &path : paths) {
            struct stat st;
            if (::lstat(QFile::encodeName(path).constData(), &st) != 0)
                continue;
            add(path);
            if (!S_ISDIR(st.st_mode))
                continue;
            // Links aren't followed, so a loop can't run on forever.
            QDirIterator it(path, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                            QDirIterator::Subdirectories);
            while (it.hasNext())
                add(it.next());
        }
        if (self)
            QMetaObject::invokeMethod(self.data(), [self, token, bytes, files, folders] {
                if (self)
                    emit self->measured(token, bytes, files, folders);
            }, Qt::QueuedConnection);
    });
}

void FileOps::checksum(const QString &path, const QString &algorithm) {
    QPointer<FileOps> self(this);
    (void)QtConcurrent::run([self, path, algorithm] {
        QCryptographicHash::Algorithm kind = QCryptographicHash::Sha256;
        if (algorithm == QLatin1String("md5"))
            kind = QCryptographicHash::Md5;
        else if (algorithm == QLatin1String("sha1"))
            kind = QCryptographicHash::Sha1;
        QString hex;
        QFile file(path);
        if (file.open(QIODevice::ReadOnly)) {
            QCryptographicHash hash(kind);
            if (hash.addData(&file))
                hex = QString::fromLatin1(hash.result().toHex());
        }
        if (self)
            QMetaObject::invokeMethod(self.data(), [self, path, algorithm, hex] {
                if (self)
                    emit self->checksummed(path, algorithm, hex);
            }, Qt::QueuedConnection);
    });
}

QString FileOps::setMode(const QString &path, int mode, bool recursive) {
    if (!canStart(Lane::Files))
        return tr("Try again once the work under way is done.");
    const auto apply = [&](const QString &item) {
        struct stat st;
        if (::lstat(QFile::encodeName(item).constData(), &st) != 0 || S_ISLNK(st.st_mode))
            return true;
        // Folders keep their search bit where the file bits ask for read.
        int bits = mode & 07777;
        return ::chmod(QFile::encodeName(item).constData(), mode_t(bits)) == 0;
    };
    if (!apply(path))
        return tr("Couldn't change the permissions of %1.").arg(QFileInfo(path).fileName());
    if (recursive && QFileInfo(path).isDir() && !QFileInfo(path).isSymLink()) {
        QDirIterator it(path, QDir::AllEntries | QDir::NoDotAndDotDot | QDir::Hidden | QDir::System,
                        QDirIterator::Subdirectories);
        while (it.hasNext()) {
            const QString item = it.next();
            const QFileInfo info(item);
            // Files inside keep their own run bits unless the folder's mode
            // says otherwise: only the read and write bits spread to files.
            if (info.isDir()) {
                if (!apply(item))
                    return tr("Couldn't change the permissions of %1.").arg(info.fileName());
            } else if (!info.isSymLink()) {
                struct stat st;
                if (::stat(QFile::encodeName(item).constData(), &st) == 0) {
                    const int fileBits = (mode & 0666) | (st.st_mode & 0111 & mode);
                    if (::chmod(QFile::encodeName(item).constData(), mode_t((mode & 07000) | fileBits)) != 0)
                        return tr("Couldn't change the permissions of %1.").arg(info.fileName());
                }
            }
        }
    }
    return {};
}
