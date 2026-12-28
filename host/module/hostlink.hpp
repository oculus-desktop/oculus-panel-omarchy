// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qlocalsocket.h>
#include <qobject.h>
#include <qqmlintegration.h>
#include <qtimer.h>
#include <qvariant.h>

/// The host's end of the manager's socket: one JSON object a line, each way.
class HostLink: public QObject {
	Q_OBJECT;
	Q_PROPERTY(QString path MEMBER mPath NOTIFY pathChanged);
	/// Answers omarchy-shell commands: PanelIpc, or anything with its targets() and call()
	Q_PROPERTY(QObject* ipc MEMBER mIpc NOTIFY ipcChanged);
	/// Where the widget goes, as the manager last said; empty until it has
	Q_PROPERTY(QVariantMap slot READ slot NOTIFY slotChanged);
	Q_PROPERTY(bool connected READ isConnected NOTIFY connectedChanged);
	QML_ELEMENT;

public:
	explicit HostLink(QObject* parent = nullptr);

	[[nodiscard]] QVariantMap slot() const { return this->mSlot; }
	[[nodiscard]] bool isConnected() const;

	Q_INVOKABLE void open();
	Q_INVOKABLE void sendWidth(qreal width);
	Q_INVOKABLE void sendPopup(bool open);
	Q_INVOKABLE void sendHover();
	Q_INVOKABLE void sendSettings(const QVariantMap& settings);
	/// Tells the manager which targets to send here, if that changed
	Q_INVOKABLE void sendTargets();

signals:
	void pathChanged();
	void ipcChanged();
	void slotChanged();
	void connectedChanged();
	/// The manager is there: send it the state
	void ready();
	/// The manager is gone, and Wingpanel's slot with it
	void lost();
	/// The list to pick from that the plugin asked for
	void selectRequested(const QString& payload);
	/// "close", "summon", "hide", "toggle" or "call"
	void command(const QString& type, const QString& payload, const QString& function);

private:
	void read();
	void receive(const QByteArray& line);
	void send(const QJsonObject& message);

	QString mPath;
	QObject* mIpc = nullptr;
	QVariantMap mSlot;
	QStringList mTargets;
	bool mTargetsSent = false;
	QLocalSocket mSocket;
	QTimer mTargetTimer;
};
