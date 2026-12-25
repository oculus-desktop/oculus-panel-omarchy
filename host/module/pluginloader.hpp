// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qvariant.h>

/// Makes the objects of a plugin's QML files. One that does not load is reported and left out.
class PluginLoader: public QObject {
	Q_OBJECT;
	QML_ELEMENT;

public:
	using QObject::QObject;

	/// Null if there is no file or it does not load. `label` names it in the log.
	Q_INVOKABLE QObject*
	create(const QString& label, const QString& path, QObject* parent, const QVariantMap& properties = {});

	/// A panel: Omarchy sets these on the panels it makes, and a panel need not declare all of them
	Q_INVOKABLE QObject* createPanel(const QString& path, QObject* parent, const QVariantMap& given);
};
