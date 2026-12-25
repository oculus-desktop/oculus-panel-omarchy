// SPDX-License-Identifier: GPL-3.0-or-later
#include <qtest.h>

#include "io/ipchandler.hpp"
#include "panelipc.hpp"

using qs::io::ipc::IpcFunction;
using qs::io::ipc::IpcHandlerRegistry;

class TestPanelIpc: public QObject {
	Q_OBJECT;

private slots:
	void callsTheFunctionsOfATarget() {
		PanelIpc ipc;
		QVERIFY(ipc.targets().isEmpty());
		QCOMPARE(ipc.call("clock", "set", {}).value("value").toString(), "no such target");

		static EngineGeneration generation;
		EngineGeneration::current = &generation;
		auto* registry = IpcHandlerRegistry::forGeneration(&generation);
		registry->handlers["clock"].functions["set"] =
		    IpcFunction {.argumentTypes = {0}, .returnType = {}, .body = [](const QStringList& a) { return a.first(); }};
		registry->handlers["clock"].functions["ring"] =
		    IpcFunction {.argumentTypes = {}, .returnType = {true}, .body = [](const QStringList&) { return "x"; }};

		QCOMPARE(ipc.targets(), QStringList {"clock"});
		QCOMPARE(ipc.call("clock", "set", {"7"}), QVariantMap({{"ok", true}, {"value", "7"}}));
		QCOMPARE(ipc.call("clock", "ring", {}), QVariantMap({{"ok", true}, {"value", ""}}));
		QCOMPARE(ipc.call("clock", "stop", {}).value("value").toString(), "no such function");
		QCOMPARE(ipc.call("clock", "set", {}).value("value").toString(), "wrong number of arguments");
		QCOMPARE(ipc.call("clock", "set", {"bad"}).value("value").toString(), "wrong kind of argument");
	}
};

QTEST_GUILESS_MAIN(TestPanelIpc)
#include "tst_panelipc.moc"
