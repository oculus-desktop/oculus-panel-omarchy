// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qjsvalue.h>
#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qvariant.h>

#include "hostlink.hpp"

/// The `shell` object a plugin is given, and what the manager's commands do to the plugin.
class PluginShell: public QObject {
	Q_OBJECT;
	Q_PROPERTY(QString pluginId MEMBER mPluginId NOTIFY pluginIdChanged);
	Q_PROPERTY(HostLink* link READ link WRITE setLink NOTIFY linkChanged);
	Q_PROPERTY(QObject* service MEMBER mService NOTIFY serviceChanged);
	Q_PROPERTY(QObject* widget MEMBER mWidget NOTIFY widgetChanged);
	Q_PROPERTY(QObject* panel MEMBER mPanel NOTIFY panelChanged);
	QML_ELEMENT;

public:
	using QObject::QObject;

	[[nodiscard]] HostLink* link() const { return this->mLink; }
	void setLink(HostLink* link);

	Q_INVOKABLE [[nodiscard]] QObject* serviceFor(const QString& id) const;
	// Its own entry only, whatever name it asks under
	Q_INVOKABLE bool updateEntryInline(const QString& id, const QVariant& settings);
	Q_INVOKABLE bool summon(const QString& id, const QVariant& payload = {});
	Q_INVOKABLE bool hide(const QString& id);
	Q_INVOKABLE bool toggle(const QString& id, const QVariant& payload = {});

	// The bar's one open popup
	Q_INVOKABLE void requestPopout(QObject* bar, QObject* owner);
	Q_INVOKABLE void releasePopout(QObject* bar, QObject* owner);

	void run(const QString& type, const QString& payload, const QString& function);

signals:
	void pluginIdChanged();
	void linkChanged();
	void serviceChanged();
	void widgetChanged();
	void panelChanged();
	/// Omarchy's menu is not a plugin here; the stand-in command takes the request to the manager
	void menuRequested(const QString& method, const QString& payload);

private:
	bool openPanel(const QString& payload);
	bool hidePanel();
	bool togglePanel(const QString& payload);
	bool call(QObject* object, const QString& function, const QJSValueList& arguments);
	[[nodiscard]] bool hasFunction(QObject* object, const QString& function);

	QString mPluginId;
	QPointer<HostLink> mLink;
	QPointer<QObject> mService;
	QPointer<QObject> mWidget;
	QPointer<QObject> mPanel;
};
