// SPDX-License-Identifier: GPL-3.0-or-later
#include <qjsonarray.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qlocalserver.h>
#include <qlocalsocket.h>
#include <qsignalspy.h>
#include <qtemporarydir.h>
#include <qtest.h>

#include "hostlink.hpp"

class Ipc: public QObject {
	Q_OBJECT;

public:
	QStringList names {"clock"};
	Q_INVOKABLE QStringList targets() const { return this->names; }
	Q_INVOKABLE QVariantMap call(const QString& target, const QString& function, const QStringList& arguments) {
		return {{"ok", target == "clock"}, {"value", function + ":" + arguments.join(',')}};
	}
};

class TestHostLink: public QObject {
	Q_OBJECT;

	QTemporaryDir dir;
	QLocalServer manager;
	Ipc ipc;

	static QJsonObject next(QLocalSocket* socket) {
		if (!QTest::qWaitFor([socket] { return socket->canReadLine(); }, 3000)) return {};
		return QJsonDocument::fromJson(socket->readLine()).object();
	}

private slots:
	void initTestCase() { QVERIFY(this->manager.listen(this->dir.filePath("host.sock"))); }

	void unconnectedSendsNothing() {
		HostLink link;
		link.open(); // no path
		QVERIFY(!link.isConnected());
		link.sendWidth(3);
		link.setProperty("ipc", QVariant::fromValue<QObject*>(&this->ipc));
		link.sendTargets();
		QVERIFY(link.slot().isEmpty());
	}

	void talks() {
		HostLink link;
		QSignalSpy ready(&link, &HostLink::ready);
		QSignalSpy lost(&link, &HostLink::lost);
		QSignalSpy slot(&link, &HostLink::slotChanged);
		QSignalSpy select(&link, &HostLink::selectRequested);
		QSignalSpy command(&link, &HostLink::command);
		link.setProperty("path", this->manager.fullServerName());
		link.setProperty("ipc", QVariant::fromValue<QObject*>(&this->ipc));
		link.open();

		QVERIFY(this->manager.waitForNewConnection(3000));
		auto* socket = this->manager.nextPendingConnection();
		QTRY_COMPARE(ready.size(), 1);

		auto targets = next(socket);
		QCOMPARE(targets.value("type").toString(), "targets");
		QCOMPARE(targets.value("targets").toArray().size(), 1);

		link.sendWidth(12.2);
		QCOMPARE(next(socket).value("width").toInt(), 13);
		link.sendPopup(true);
		QVERIFY(next(socket).value("open").toBool());
		link.sendSettings({{"a", 1}});
		QCOMPARE(next(socket).value("settings").toObject().value("a").toInt(), 1);
		link.sendHover();
		QCOMPARE(next(socket).value("type").toString(), "hover");

		// Unchanged targets are not sent again
		link.sendTargets();
		this->ipc.names += "other";
		link.sendTargets();
		QCOMPARE(next(socket).value("targets").toArray().size(), 2);

		socket->write("not json\n{\"type\":\"unknown\"}\n");
		socket->write("{\"type\":\"slot\",\"x\":4,\"visible\":true}\n");
		socket->write("{\"type\":\"select\",\"payload\":\"p\"}\n");
		socket->write("{\"type\":\"call\",\"payload\":\"q\",\"function\":\"f\"}\n");
		socket->write("{\"type\":\"ipc\",\"seq\":7,\"target\":\"clock\",\"function\":\"set\",\"args\":[\"a\",\"b\"]}\n");
		socket->flush();

		auto result = next(socket);
		QCOMPARE(result.value("seq").toInt(), 7);
		QVERIFY(result.value("ok").toBool());
		QCOMPARE(result.value("value").toString(), "set:a,b");
		QCOMPARE(slot.size(), 1);
		QCOMPARE(link.slot().value("x").toInt(), 4);
		QCOMPARE(select.takeFirst().at(0).toString(), "p");
		QCOMPARE(command.takeFirst(), QVariantList({"call", "q", "f"}));

		socket->disconnectFromServer();
		QTRY_COMPARE(lost.size(), 1);
		QVERIFY(!link.isConnected());
	}
};

QTEST_GUILESS_MAIN(TestHostLink)
#include "tst_hostlink.moc"
