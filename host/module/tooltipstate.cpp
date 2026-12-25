// SPDX-License-Identifier: GPL-3.0-or-later
#include "tooltipstate.hpp"

TooltipState::TooltipState(QObject* parent): QObject(parent) {
	this->mTimer.setSingleShot(true);
	QObject::connect(&this->mTimer, &QTimer::timeout, this, [this] {
		this->mShown = true;
		emit this->changed();
	});
}

void TooltipState::show(QQuickItem* target, const QString& text) {
	if (target == nullptr || text.isEmpty()) return;
	this->mTarget = target;
	this->mText = text;
	this->mShown = false;
	this->mTimer.start(this->mDelay);
	emit this->changed();
}

void TooltipState::hide(QQuickItem* target) {
	if (target != nullptr && target != this->mTarget) return;
	this->mTimer.stop();
	this->mShown = false;
	this->mTarget = nullptr;
	emit this->changed();
}
