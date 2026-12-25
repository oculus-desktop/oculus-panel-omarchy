// SPDX-License-Identifier: GPL-3.0-or-later
#include "selectmodel.hpp"

#include <qfile.h>
#include <qjsonarray.h>
#include <qjsondocument.h>
#include <qjsonobject.h>

QVariantList SelectModel::shown() const {
	QVariantList shown;
	for (const auto& row: this->mRows) {
		auto map = row.toMap();
		QString words = map.value("label").toString() + " " + map.value("subtext").toString();
		if (words.contains(this->mFilter, Qt::CaseInsensitive)) shown += row;
	}
	return shown;
}

void SelectModel::setFilter(const QString& filter) {
	if (filter == this->mFilter) return;
	this->mFilter = filter;
	emit this->shownChanged();
}

bool SelectModel::show(const QString& payload) {
	auto request = QJsonDocument::fromJson(payload.toUtf8()).object();
	if (!request.value("options").isArray()) return false;

	this->cancel(); // one list at a time; whoever waits for the last one gets no answer

	this->mRows.clear();
	for (const auto& option: request.value("options").toArray()) {
		// "icon\tlabel\tsubtext", with only the label required
		auto parts = option.toVariant().toString().split('\t');
		auto icon = parts.size() > 1 ? parts.takeFirst() : QString();
		auto label = parts.takeFirst();
		auto subtext = parts.join('\t');
		this->mRows += QVariantMap {
		    {"icon", icon},
		    {"label", label},
		    {"subtext", subtext},
		    {"value", subtext.isEmpty() ? label : label + '\t' + subtext},
		};
	}

	this->mChosen.clear();
	for (const auto& value: request.value("selected").toArray()) this->mChosen += value.toVariant().toString();
	this->mFilter.clear();
	this->mRequest = request.toVariantMap();
	this->mActive = true;

	emit this->chosenChanged();
	emit this->shownChanged();
	emit this->requestChanged();
	return true;
}

void SelectModel::pick(int index) {
	auto rows = this->shown();
	if (!this->mActive || index < 0 || index >= rows.size()) return;
	auto value = rows.at(index).toMap().value("value").toString();

	if (!this->multiple()) {
		this->finish(&value);
		return;
	}
	if (!this->mChosen.removeOne(value)) this->mChosen += value;
	emit this->chosenChanged();
}

void SelectModel::apply() {
	auto answer = QString::fromUtf8(
	    QJsonDocument(QJsonArray::fromStringList(this->mChosen)).toJson(QJsonDocument::Compact)
	);
	this->finish(&answer);
}

void SelectModel::cancel() { this->finish(nullptr); }

void SelectModel::finish(const QString* answer) {
	if (!this->mActive) return;
	auto selection = this->mRequest.value("selectionFile").toString();
	auto done = this->mRequest.value("doneFile").toString();
	this->mActive = false;
	emit this->requestChanged();
	if (done.isEmpty()) return;

	if (answer != nullptr) {
		QFile file(selection);
		if (file.open(QIODevice::WriteOnly | QIODevice::Truncate)) file.write(answer->toUtf8() + '\n');
	}
	// Last, since it is what the waiting command watches for
	QFile file(done);
	if (!file.open(QIODevice::WriteOnly | QIODevice::Truncate)) qWarning("Cannot answer %s", qUtf8Printable(done));
}
