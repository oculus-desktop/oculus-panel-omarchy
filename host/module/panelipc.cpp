// SPDX-License-Identifier: GPL-3.0-or-later
#include "panelipc.hpp"

#include "core/generation.hpp"
#include "io/ipchandler.hpp"

using qs::io::ipc::IpcCallStorage;
using qs::io::ipc::IpcHandlerRegistry;

namespace {

IpcHandlerRegistry* registry(const QObject* object) {
	auto* generation = EngineGeneration::findObjectGeneration(object);
	if (!generation) generation = EngineGeneration::currentGeneration();
	return generation ? IpcHandlerRegistry::forGeneration(generation) : nullptr;
}

QVariantMap answer(bool ok, const QString& value) { return {{"ok", ok}, {"value", value}}; }

} // namespace

QStringList PanelIpc::targets() const {
	QStringList targets;
	auto* handlers = registry(this);
	if (!handlers) return targets;

	// The registry only lists its targets as text
	for (const auto& line: handlers->listTargets(0).split('\n')) {
		if (line.startsWith("Target ")) targets += line.mid(7);
	}
	return targets;
}

QVariantMap PanelIpc::call(const QString& target, const QString& function, const QStringList& arguments)
    const {
	auto* handlers = registry(this);
	auto* handler = handlers ? handlers->findHandler(target) : nullptr;
	if (!handler) return answer(false, "no such target");

	auto* func = handler->findFunction(function);
	if (!func) return answer(false, "no such function");
	if (func->argumentTypes.length() != arguments.length()) return answer(false, "wrong number of arguments");

	auto storage = IpcCallStorage(*func);
	for (auto i = 0; i < arguments.length(); i++) {
		if (!storage.setArgumentStr(i, arguments.value(i))) return answer(false, "wrong kind of argument");
	}

	func->invoke(handler, storage);
	return answer(true, func->returnType.isVoid() ? QString() : storage.getReturnStr());
}
