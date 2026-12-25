// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qobject.h>
#include <qqmlintegration.h>
#include <qstringlist.h>
#include <qvariant.h>

/// The list behind omarchy-menu-select: asked for by the plugin, answered through the two files it names, as
/// Omarchy's menu does.
class SelectModel: public QObject {
	Q_OBJECT;
	Q_PROPERTY(bool active READ active NOTIFY requestChanged);
	Q_PROPERTY(bool multiple READ multiple NOTIFY requestChanged);
	Q_PROPERTY(QString prompt READ prompt NOTIFY requestChanged);
	/// The rows that match the filter: icon, label, subtext and value
	Q_PROPERTY(QVariantList shown READ shown NOTIFY shownChanged);
	Q_PROPERTY(QString filter READ filter WRITE setFilter NOTIFY shownChanged);
	Q_PROPERTY(QStringList chosen READ chosen NOTIFY chosenChanged);
	QML_ELEMENT;

public:
	using QObject::QObject;

	[[nodiscard]] bool active() const { return this->mActive; }
	[[nodiscard]] bool multiple() const { return this->mRequest.value("multiple").toBool(); }
	[[nodiscard]] QString prompt() const { return this->mRequest.value("prompt").toString(); }
	[[nodiscard]] QVariantList shown() const;
	[[nodiscard]] QString filter() const { return this->mFilter; }
	[[nodiscard]] QStringList chosen() const { return this->mChosen; }
	void setFilter(const QString& filter);

	/// False if the payload asks for no list
	Q_INVOKABLE bool show(const QString& payload);
	/// The row at this place among those shown
	Q_INVOKABLE void pick(int index);
	Q_INVOKABLE void apply();
	Q_INVOKABLE void cancel();

signals:
	void requestChanged();
	void shownChanged();
	void chosenChanged();

private:
	void finish(const QString* answer);

	bool mActive = false;
	QVariantMap mRequest;
	QVariantList mRows;
	QString mFilter;
	QStringList mChosen;
};
