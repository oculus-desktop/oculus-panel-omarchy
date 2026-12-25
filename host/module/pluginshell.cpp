// SPDX-License-Identifier: GPL-3.0-or-later
#include "pluginshell.hpp"

#include <qjsengine.h>
#include <qqmlengine.h>

namespace {

const QString MENU = QStringLiteral("omarchy.menu");

QString text(const QVariant& value, const QString& fallback = QString()) {
	auto string = value.toString();
	return string.isEmpty() ? fallback : string;
}

// A plugin's function is called the way its own code would call it, whatever types it declares
QJSValue function(QObject* object, const QString& name) {
	auto* engine = qjsEngine(object);
	if (engine == nullptr) return {};
	QJSEngine::setObjectOwnership(object, QJSEngine::CppOwnership);
	return engine->newQObject(object).property(name);
}

} // namespace

void PluginShell::setLink(HostLink* link) {
	if (link == this->mLink) return;
	if (this->mLink != nullptr) this->mLink->disconnect(this);
	this->mLink = link;
	if (link != nullptr) QObject::connect(link, &HostLink::command, this, &PluginShell::run);
	emit this->linkChanged();
}

QObject* PluginShell::serviceFor(const QString& id) const { return id == this->mPluginId ? this->mService : nullptr; }

bool PluginShell::updateEntryInline(const QString& /*id*/, const QVariant& settings) {
	auto value = settings.metaType() == QMetaType::fromType<QJSValue>() ? settings.value<QJSValue>().toVariant()
	                                                                     : settings;
	if (value.metaType().id() != QMetaType::QVariantMap || this->mLink == nullptr) return false;
	this->mLink->sendSettings(value.toMap());
	return true;
}

bool PluginShell::summon(const QString& id, const QVariant& payload) {
	if (id == MENU) {
		emit this->menuRequested("summon", text(payload, "{}"));
		return true;
	}
	return id == this->mPluginId && this->openPanel(text(payload));
}

bool PluginShell::hide(const QString& id) { return id == this->mPluginId && this->hidePanel(); }

bool PluginShell::toggle(const QString& id, const QVariant& payload) {
	if (id == MENU) {
		emit this->menuRequested("toggle", text(payload, "{}"));
		return true;
	}
	return id == this->mPluginId && this->togglePanel(text(payload));
}

bool PluginShell::hasFunction(QObject* object, const QString& name) {
	return object != nullptr && function(object, name).isCallable();
}

bool PluginShell::call(QObject* object, const QString& name, const QJSValueList& arguments) {
	if (object == nullptr) return false;
	auto callable = function(object, name);
	if (!callable.isCallable()) return false;

	auto result = callable.callWithInstance(qjsEngine(object)->newQObject(object), arguments);
	if (result.isError()) qWarning("%s: %s", qUtf8Printable(name), qUtf8Printable(result.toString()));
	return true;
}

bool PluginShell::openPanel(const QString& payload) { return this->call(this->mPanel, "open", {payload}); }

bool PluginShell::hidePanel() { return this->call(this->mPanel, "close", {}); }

bool PluginShell::togglePanel(const QString& payload) {
	bool opened = this->mPanel != nullptr && this->mPanel->property("opened").toBool();
	return opened ? this->hidePanel() : this->openPanel(payload);
}

void PluginShell::requestPopout(QObject* bar, QObject* owner) {
	if (bar == nullptr) return;
	auto* active = bar->property("activePopout").value<QObject*>();
	if (active != nullptr && active != owner) this->call(active, "close", {});
	bar->setProperty("activePopout", QVariant::fromValue(owner));
}

void PluginShell::releasePopout(QObject* bar, QObject* owner) {
	if (bar != nullptr && bar->property("activePopout").value<QObject*>() == owner) {
		bar->setProperty("activePopout", QVariant::fromValue<QObject*>(nullptr));
	}
}

void PluginShell::run(const QString& type, const QString& payload, const QString& name) {
	if (type == "close") {
		this->call(this->mWidget, "close", {});
		if (this->mPanel != nullptr && this->mPanel->property("opened").toBool()) this->hidePanel();
	} else if (type == "summon") {
		this->openPanel(payload);
	} else if (type == "hide") {
		this->hidePanel();
	} else if (type == "toggle") {
		this->togglePanel(payload);
	} else if (type == "call") {
		auto* target = this->hasFunction(this->mPanel, name) ? this->mPanel.data() : this->mWidget.data();
		this->call(target, name, {payload});
	}
}
