// What PanelIpc uses of Quickshell's IpcHandler registry, for testing it without building Quickshell
#pragma once

#include <functional>

#include <qlist.h>
#include <qmap.h>
#include <qstring.h>
#include <qstringlist.h>

#include "core/generation.hpp"

namespace qs::io::ipc {

struct IpcType {
	bool nothing = false;
	[[nodiscard]] bool isVoid() const { return this->nothing; }
};

class IpcCallStorage;

struct IpcFunction {
	QList<int> argumentTypes;
	IpcType returnType;
	std::function<QString(const QStringList&)> body;
	template <typename Handler>
	void invoke(Handler* handler, IpcCallStorage& storage) const;
};

// An argument that reads "bad" stands for one of the wrong type
class IpcCallStorage {
public:
	explicit IpcCallStorage(const IpcFunction& /*function*/) {}
	bool setArgumentStr(int /*index*/, const QString& value) {
		this->arguments += value;
		return value != "bad";
	}
	[[nodiscard]] QString getReturnStr() const { return this->result; }
	QStringList arguments;
	QString result;
};

template <typename Handler>
void IpcFunction::invoke(Handler* /*handler*/, IpcCallStorage& storage) const {
	storage.result = this->body(storage.arguments);
}

struct IpcHandler {
	QMap<QString, IpcFunction> functions;
	IpcFunction* findFunction(const QString& name) {
		auto found = this->functions.find(name);
		return found == this->functions.end() ? nullptr : &found.value();
	}
};

class IpcHandlerRegistry {
public:
	static IpcHandlerRegistry* forGeneration(EngineGeneration* /*generation*/) {
		static IpcHandlerRegistry registry;
		return &registry;
	}
	QMap<QString, IpcHandler> handlers;
	IpcHandler* findHandler(const QString& target) {
		auto found = this->handlers.find(target);
		return found == this->handlers.end() ? nullptr : &found.value();
	}
	[[nodiscard]] QString listTargets(int /*indent*/) const {
		QString text;
		for (const auto& name: this->handlers.keys()) text += "Target " + name + "\n  function x(): void\n";
		return text;
	}
};

} // namespace qs::io::ipc
