// SPDX-License-Identifier: GPL-3.0-or-later
#include "pluginloader.hpp"

#include <qqmlcomponent.h>
#include <qqmlcontext.h>
#include <qqmlengine.h>
#include <qqmlproperty.h>
#include <qquickitem.h>
#include <qurl.h>

QObject* PluginLoader::create(
    const QString& label,
    const QString& path,
    QObject* parent,
    const QVariantMap& properties
) {
	auto* engine = qmlEngine(this);
	if (path.isEmpty() || engine == nullptr) return nullptr;

	QQmlComponent component(engine, QUrl::fromLocalFile(path));
	auto* object = component.isReady() ? component.beginCreate(engine->rootContext()) : nullptr;
	if (object == nullptr) {
		qWarning("%s: %s", qUtf8Printable(label), qUtf8Printable(component.errorString()));
		return nullptr;
	}

	object->setParent(parent);
	if (auto* item = qobject_cast<QQuickItem*>(object)) item->setParentItem(qobject_cast<QQuickItem*>(parent));
	component.setInitialProperties(object, properties);
	component.completeCreate();
	return object;
}

QObject* PluginLoader::createPanel(const QString& path, QObject* parent, const QVariantMap& given) {
	auto* panel = this->create("panel", path, parent);
	if (panel == nullptr) return nullptr;

	for (auto it = given.cbegin(); it != given.cend(); ++it) {
		// Some declare them read-only, to set for themselves; one of those must not stop the rest of the plugin
		QQmlProperty property(panel, it.key(), qmlContext(panel));
		if (property.isValid() && property.isWritable()) property.write(it.value());
	}
	return panel;
}
