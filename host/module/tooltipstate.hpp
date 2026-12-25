// SPDX-License-Identifier: GPL-3.0-or-later
#pragma once

#include <qobject.h>
#include <qpointer.h>
#include <qqmlintegration.h>
#include <qquickitem.h>
#include <qtimer.h>

/// Which tooltip the bar shows: the one last asked for, after a moment over its widget.
class TooltipState: public QObject {
	Q_OBJECT;
	Q_PROPERTY(QQuickItem* target READ target NOTIFY changed);
	Q_PROPERTY(QString text READ text NOTIFY changed);
	Q_PROPERTY(bool shown READ shown NOTIFY changed);
	Q_PROPERTY(int delay MEMBER mDelay NOTIFY delayChanged);
	QML_ELEMENT;

public:
	explicit TooltipState(QObject* parent = nullptr);

	[[nodiscard]] QQuickItem* target() const { return this->mTarget; }
	[[nodiscard]] QString text() const { return this->mText; }
	[[nodiscard]] bool shown() const { return this->mShown && this->mTarget != nullptr; }

	Q_INVOKABLE void show(QQuickItem* target, const QString& text);
	/// Only the widget it belongs to, or nobody in particular, takes it away
	Q_INVOKABLE void hide(QQuickItem* target = nullptr);

signals:
	void changed();
	void delayChanged();

private:
	QPointer<QQuickItem> mTarget;
	QString mText;
	bool mShown = false;
	int mDelay = 500;
	QTimer mTimer;
};
