// SPDX-License-Identifier: GPL-3.0-or-later
// The plugin's IpcHandlers, for the shell to call when the manager passes on an omarchy-shell command. Quickshell
// only answers those over its own socket, which stays inside the plugin's sandbox.
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qstringlist.h>
#include <qvariant.h>

class PanelIpc: public QObject {
	Q_OBJECT;
	QML_ELEMENT;

public:
	explicit PanelIpc(QObject* parent = nullptr): QObject(parent) {}

	Q_INVOKABLE [[nodiscard]] QStringList targets() const;
	// {ok, value}: the function's return value, or why it was not called
	Q_INVOKABLE [[nodiscard]] QVariantMap
	call(const QString& target, const QString& function, const QStringList& arguments) const;
};
