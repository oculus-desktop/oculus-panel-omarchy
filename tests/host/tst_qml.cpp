// SPDX-License-Identifier: GPL-3.0-or-later
// The classes that work on QML objects: PluginShell, PluginLoader, TooltipState and PanelAttach.
#include <qfile.h>
#include <qlocalserver.h>
#include <qlocalsocket.h>
#include <qqmlcomponent.h>
#include <qqmlengine.h>
#include <qquickitem.h>
#include <qquickwindow.h>
#include <qsignalspy.h>
#include <qtemporarydir.h>
#include <qtest.h>

#include "panelattach.hpp"
#include "pluginloader.hpp"
#include "pluginshell.hpp"
#include "tooltipstate.hpp"

namespace {

const char* PANEL = R"(
import QtQuick
Item {
  property var shell: null
  property bool opened: false
  readonly property string pluginId: "fixed"
  property var seen: []
  function open(payload) { opened = true; seen = seen.concat("open " + payload) }
  function close() { opened = false; seen = seen.concat("close") }
  function hello(payload) { seen = seen.concat("hello " + payload) }
  function broken(payload) { throw new Error("broken") }
}
)";

const char* WIDGET = R"(
import QtQuick
Item {
  property string moduleName
  property int closed: 0
  property string said
  function close() { closed++ }
  function only(payload) { said = payload }
}
)";

} // namespace

class TestQml: public QObject {
	Q_OBJECT;

	QTemporaryDir dir;
	QQmlEngine engine;
	QScopedPointer<QObject> root;

	void write(const QString& name, const QByteArray& text) {
		QFile file(this->dir.filePath(name));
		if (file.open(QIODevice::WriteOnly)) file.write(text);
	}
	// The files are all written before the first load: the engine remembers what a folder held
	QString file(const QString& name) const { return this->dir.filePath(name); }

	PluginLoader* loader() { return this->root->property("loader").value<PluginLoader*>(); }
	static QStringList seen(QObject* panel) { return panel->property("seen").toStringList(); }

private slots:
	void initTestCase() {
		qmlRegisterType<PluginLoader>("Test", 1, 0, "PluginLoader");
		QQmlComponent component(&this->engine);
		component.setData("import QtQuick\nimport Test\nItem { property var loader: PluginLoader {} }", QUrl());
		this->root.reset(component.create());
		QVERIFY2(this->root, qPrintable(component.errorString()));
		this->write("Bad.qml", "Item {");
		this->write("W.qml", WIDGET);
		this->write("P.qml", PANEL);
	}

	void loads() {
		QVERIFY(!this->loader()->create("none", "", this->root.data()));
		QTest::ignoreMessage(QtWarningMsg, QRegularExpression("^bad: "));
		QVERIFY(!this->loader()->create("bad", this->file("Bad.qml"), this->root.data()));
		PluginLoader lone;
		QVERIFY(!lone.create("x", "x.qml", nullptr));

		auto* widget =
		    this->loader()->create("widget", this->file("W.qml"), this->root.data(), {{"moduleName", "a"}});
		QVERIFY(widget);
		QCOMPARE(widget->property("moduleName").toString(), "a");
		QCOMPARE(qobject_cast<QQuickItem*>(widget)->parentItem(), this->root.data());

		auto* panel = this->loader()->createPanel(
		    this->file("P.qml"),
		    this->root.data(),
		    {{"shell", "s"}, {"pluginId", "other"}, {"manifest", 1}}
		);
		QVERIFY(panel);
		QCOMPARE(panel->property("shell").toString(), "s");
		QCOMPARE(panel->property("pluginId").toString(), "fixed");
		QVERIFY(!this->loader()->createPanel("", this->root.data(), {}));
	}

	void shellDrivesThePlugin() {
		auto* panel = this->loader()->create("panel", this->file("P.qml"), this->root.data());
		auto* widget = this->loader()->create("widget", this->file("W.qml"), this->root.data());
		PluginShell shell;
		shell.setProperty("pluginId", "me");
		QObject service;
		shell.setProperty("service", QVariant::fromValue(&service));
		QCOMPARE(shell.serviceFor("me"), &service);
		QCOMPARE(shell.serviceFor("them"), nullptr);

		// Nothing to open yet
		QVERIFY(!shell.summon("me"));
		QVERIFY(!shell.hide("me"));
		shell.run("close", "", "");
		shell.run("call", "", "nothing");

		shell.setProperty("panel", QVariant::fromValue(panel));
		shell.setProperty("widget", QVariant::fromValue(widget));
		QVERIFY(!shell.summon("them"));
		QVERIFY(!shell.toggle("them"));
		QVERIFY(!shell.hide("them"));
		QVERIFY(shell.summon("me", "x"));
		QVERIFY(shell.toggle("me"));
		QVERIFY(shell.toggle("me", "y"));
		QVERIFY(shell.hide("me"));
		QCOMPARE(seen(panel), QStringList({"open x", "close", "open y", "close"}));

		panel->setProperty("seen", QVariantList());
		shell.run("summon", "1", "");
		shell.run("close", "", "");
		shell.run("toggle", "2", "");
		shell.run("hide", "", "");
		shell.run("call", "3", "hello");
		shell.run("call", "4", "only");
		shell.run("other", "", "");
		QTest::ignoreMessage(QtWarningMsg, QRegularExpression("^broken: .*broken"));
		shell.run("call", "", "broken");
		QCOMPARE(seen(panel), QStringList({"open 1", "close", "open 2", "close", "hello 3"}));
		QCOMPARE(widget->property("said").toString(), "4");
		QCOMPARE(widget->property("closed").toInt(), 1);
	}

	void menuGoesOutside() {
		PluginShell shell;
		QSignalSpy menu(&shell, &PluginShell::menuRequested);
		QVERIFY(shell.summon("omarchy.menu"));
		QVERIFY(shell.toggle("omarchy.menu", "{\"a\":1}"));
		QCOMPARE(menu.takeFirst(), QVariantList({"summon", "{}"}));
		QCOMPARE(menu.takeFirst(), QVariantList({"toggle", "{\"a\":1}"}));
	}

	void oneOpenPopout() {
		auto* first = this->loader()->create("a", this->file("W.qml"), this->root.data());
		auto* second = this->loader()->create("b", this->file("W.qml"), this->root.data());
		QObject bar;
		bar.setProperty("activePopout", QVariant::fromValue<QObject*>(nullptr));
		PluginShell shell;
		shell.requestPopout(nullptr, first);
		shell.releasePopout(nullptr, first);
		shell.requestPopout(&bar, first);
		shell.requestPopout(&bar, second);
		QCOMPARE(first->property("closed").toInt(), 1);
		shell.releasePopout(&bar, first);
		QCOMPARE(bar.property("activePopout").value<QObject*>(), second);
		shell.releasePopout(&bar, second);
		QCOMPARE(bar.property("activePopout").value<QObject*>(), nullptr);
	}

	void settingsAndCommandsGoThroughTheLink() {
		QLocalServer manager;
		QVERIFY(manager.listen(this->dir.filePath("host.sock")));
		PluginShell shell;
		QVERIFY(!shell.updateEntryInline("x", QVariantMap()));
		HostLink link;
		link.setProperty("path", manager.fullServerName());
		shell.setLink(&link);
		shell.setLink(&link);
		QCOMPARE(shell.link(), &link);
		link.open();
		QVERIFY(manager.waitForNewConnection(3000));
		auto* socket = manager.nextPendingConnection();
		QTRY_VERIFY(link.isConnected());

		QVERIFY(!shell.updateEntryInline("x", 3));
		auto value = this->engine.evaluate("({ a: 1 })");
		QVERIFY(shell.updateEntryInline("x", QVariant::fromValue(value)));
		QTRY_VERIFY(socket->canReadLine());
		QVERIFY(socket->readLine().contains("\"a\":1"));

		auto* panel = this->loader()->create("panel", this->file("P.qml"), this->root.data());
		shell.setProperty("panel", QVariant::fromValue(panel));
		socket->write("{\"type\":\"summon\",\"payload\":\"z\"}\n");
		socket->flush();
		QTRY_COMPARE(seen(panel), QStringList {"open z"});

		shell.setLink(nullptr);
	}

	void tooltip() {
		TooltipState tooltip;
		tooltip.setProperty("delay", 10);
		QQuickItem one;
		QQuickItem two;
		tooltip.show(nullptr, "x");
		tooltip.show(&one, "");
		QCOMPARE(tooltip.target(), nullptr);
		tooltip.show(&one, "words");
		QVERIFY(!tooltip.shown());
		QTRY_VERIFY(tooltip.shown());
		QCOMPARE(tooltip.text(), "words");
		tooltip.hide(&two);
		QVERIFY(tooltip.shown());
		tooltip.hide(&one);
		QVERIFY(!tooltip.shown());
		tooltip.show(&two, "more");
		tooltip.hide();
		QTest::qWait(30);
		QVERIFY(!tooltip.shown());
	}

	// Without Wayland there is nothing to attach to: it must only stay out of the way
	void attachWithoutWayland() {
		PanelAttach attach;
		QSignalSpy changed(&attach, &PanelAttach::itemChanged);
		QQuickWindow window;
		auto* item = new QQuickItem();
		attach.setItem(item);
		attach.setItem(item);
		QCOMPARE(attach.item(), item);
		item->setParentItem(window.contentItem());
		window.show();
		QVERIFY(QTest::qWaitForWindowExposed(&window));
		window.requestUpdate();
		QTest::qWait(100);
		item->setParentItem(nullptr);
		auto* second = new QQuickItem(window.contentItem());
		attach.setItem(second);
		attach.setItem(nullptr);
		QCOMPARE(changed.size(), 3);
		delete item;
	}
};

QTEST_MAIN(TestQml)
#include "tst_qml.moc"
