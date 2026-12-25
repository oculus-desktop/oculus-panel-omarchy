// SPDX-License-Identifier: GPL-3.0-or-later
#include <qfile.h>
#include <qjsonarray.h>
#include <qjsondocument.h>
#include <qjsonobject.h>
#include <qtemporarydir.h>
#include <qtest.h>

#include "selectmodel.hpp"

class TestSelectModel: public QObject {
	Q_OBJECT;

	QTemporaryDir dir;

	QString payload(const QString& name, bool multiple) {
		QJsonObject request {
		    {"options", QJsonArray {"One", "i\tTwo\tmore\ttext", "Three\t\t"}},
		    {"prompt", "Pick"},
		    {"multiple", multiple},
		    {"selected", QJsonArray {"One"}},
		    {"selectionFile", this->dir.filePath(name + ".answer")},
		    {"doneFile", this->dir.filePath(name + ".done")},
		};
		return QString::fromUtf8(QJsonDocument(request).toJson());
	}

	QByteArray read(const QString& name) {
		QFile file(this->dir.filePath(name));
		return file.open(QIODevice::ReadOnly) ? file.readAll() : QByteArray("(none)");
	}

private slots:
	void refusesWhatIsNoList() {
		SelectModel model;
		QVERIFY(!model.show("nonsense"));
		QVERIFY(!model.show("{\"options\":3}"));
		QVERIFY(!model.active());
		model.pick(0);
		model.cancel();
	}

	void picksOne() {
		SelectModel model;
		QVERIFY(model.show(this->payload("a", false)));
		QCOMPARE(model.prompt(), "Pick");
		QVERIFY(!model.multiple());
		QCOMPARE(model.shown().size(), 3);
		auto two = model.shown().at(1).toMap();
		QCOMPARE(two.value("icon").toString(), "i");
		QCOMPARE(two.value("subtext").toString(), "more\ttext");

		model.setFilter("MORE");
		model.setFilter("MORE");
		QCOMPARE(model.filter(), "MORE");
		QCOMPARE(model.shown().size(), 1);
		model.pick(5);
		model.pick(0);
		QVERIFY(!model.active());
		QCOMPARE(this->read("a.answer"), "Two\tmore\ttext\n");
		QCOMPARE(this->read("a.done"), "");
	}

	void picksSeveral() {
		SelectModel model;
		QVERIFY(model.show(this->payload("b", true)));
		QCOMPARE(model.chosen(), QStringList {"One"});
		model.pick(0);
		QVERIFY(model.chosen().isEmpty());
		model.pick(0);
		model.apply();
		QCOMPARE(this->read("b.answer"), "[\"One\"]\n");
	}

	void cancelledOrReplacedGetsNoAnswer() {
		SelectModel model;
		QVERIFY(model.show(this->payload("c", false)));
		QVERIFY(model.show(this->payload("d", false)));
		QCOMPARE(this->read("c.done"), "");
		QCOMPARE(this->read("c.answer"), "(none)");
		model.cancel();
		QCOMPARE(this->read("d.answer"), "(none)");
		QCOMPARE(this->read("d.done"), "");
	}

	void filesThatCannotBeWritten() {
		SelectModel model;
		QVERIFY(model.show("{\"options\":[\"x\"],\"doneFile\":\"/nonexistent/done\"}"));
		QTest::ignoreMessage(QtWarningMsg, "Cannot answer /nonexistent/done");
		model.cancel();
		// Without files there is nothing to write
		QVERIFY(model.show("{\"options\":[\"x\"]}"));
		model.pick(0);
		QVERIFY(!model.active());
	}
};

QTEST_GUILESS_MAIN(TestSelectModel)
#include "tst_selectmodel.moc"
