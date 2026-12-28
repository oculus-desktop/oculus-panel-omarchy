// SPDX-License-Identifier: GPL-3.0-or-later
#include "hostlink.hpp"

#include <qjsonarray.h>
#include <qjsondocument.h>
#include <qjsonobject.h>

HostLink::HostLink(QObject* parent): QObject(parent) {
	QObject::connect(&this->mSocket, &QLocalSocket::readyRead, this, &HostLink::read);
	QObject::connect(&this->mSocket, &QLocalSocket::connected, this, [this] {
		this->mTargetsSent = false;
		this->mTargetTimer.start();
		emit this->connectedChanged();
		emit this->ready();
		this->sendTargets();
	});
	QObject::connect(&this->mSocket, &QLocalSocket::disconnected, this, [this] {
		this->mTargetTimer.stop();
		emit this->connectedChanged();
		emit this->lost();
	});

	// A plugin may make its IpcHandlers at any time
	this->mTargetTimer.setInterval(2000);
	QObject::connect(&this->mTargetTimer, &QTimer::timeout, this, &HostLink::sendTargets);
}

bool HostLink::isConnected() const { return this->mSocket.state() == QLocalSocket::ConnectedState; }

void HostLink::open() {
	if (!this->mPath.isEmpty()) this->mSocket.connectToServer(this->mPath);
}

void HostLink::send(const QJsonObject& message) {
	if (!this->isConnected()) return;
	this->mSocket.write(QJsonDocument(message).toJson(QJsonDocument::Compact) + '\n');
	this->mSocket.flush();
}

void HostLink::sendWidth(qreal width) { this->send({{"type", "width"}, {"width", qCeil(width)}}); }

void HostLink::sendPopup(bool open) { this->send({{"type", "popup"}, {"open", open}}); }

void HostLink::sendHover() { this->send({{"type", "hover"}}); }

void HostLink::sendSettings(const QVariantMap& settings) {
	this->send({{"type", "settings"}, {"settings", QJsonObject::fromVariantMap(settings)}});
}

void HostLink::sendTargets() {
	if (this->mIpc == nullptr || !this->isConnected()) return;

	QStringList targets;
	QMetaObject::invokeMethod(this->mIpc, "targets", Q_RETURN_ARG(QStringList, targets));
	if (this->mTargetsSent && targets == this->mTargets) return;

	this->mTargets = targets;
	this->mTargetsSent = true;
	this->send({{"type", "targets"}, {"targets", QJsonArray::fromStringList(targets)}});
}

void HostLink::read() {
	while (this->mSocket.canReadLine()) this->receive(this->mSocket.readLine());
}

void HostLink::receive(const QByteArray& line) {
	auto message = QJsonDocument::fromJson(line).object();
	auto type = message.value("type").toString();

	if (type == "slot") {
		this->mSlot = message.toVariantMap();
		emit this->slotChanged();
	} else if (type == "ipc") {
		QStringList arguments;
		for (const auto& argument: message.value("args").toArray()) arguments += argument.toString();

		QVariantMap result;
		if (this->mIpc != nullptr) {
			QMetaObject::invokeMethod(
			    this->mIpc,
			    "call",
			    Q_RETURN_ARG(QVariantMap, result),
			    Q_ARG(QString, message.value("target").toString()),
			    Q_ARG(QString, message.value("function").toString()),
			    Q_ARG(QStringList, arguments)
			);
		}
		this->send(
		    {{"type", "ipc-result"},
		     {"seq", message.value("seq")},
		     {"ok", result.value("ok").toBool()},
		     {"value", result.value("value").toString()}}
		);
	} else if (type == "select") {
		emit this->selectRequested(message.value("payload").toString());
	} else if (type == "close" || type == "summon" || type == "hide" || type == "toggle" || type == "call") {
		emit this->command(type, message.value("payload").toString(), message.value("function").toString());
	}
}
