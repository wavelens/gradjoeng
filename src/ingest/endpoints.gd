# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

class_name Endpoints

const EVENTS_PATH := "api/v1/metrics/events"


static func api_url(base: String, path: String) -> String:
	return "%s/%s" % [base.rstrip("/"), path]


static func events_url(base: String) -> String:
	var url := "%s?events=%s" % [api_url(base, EVENTS_PATH), ",".join(EventParser.STREAMED_EVENT_PATTERNS)]
	if url.begins_with("https://"):
		return "wss://" + url.trim_prefix("https://")
	if url.begins_with("http://"):
		return "ws://" + url.trim_prefix("http://")
	return url


static func bearer(token: String) -> PackedStringArray:
	return PackedStringArray(["Authorization: Bearer %s" % token]) if token else PackedStringArray()
