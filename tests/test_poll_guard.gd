# SPDX-FileCopyrightText: 2026 Wavelens GmbH <info@wavelens.io>
#
# SPDX-License-Identifier: MIT

extends Suite


class FakeRequest:
	var downloaded := 0
	var cancelled := false

	func get_downloaded_bytes() -> int:
		return downloaded

	func cancel_request() -> void:
		cancelled = true


func test_a_request_without_bytes_is_dropped_after_the_stall_and_the_key_pauses() -> void:
	var guard := PollGuard.new()
	var request := FakeRequest.new()
	guard.begin("workers", request, 100.0)
	equal(guard.reap(100.0 + PollGuard.STALL - 1.0), [], "kept before the stall")
	var dropped := guard.reap(100.0 + PollGuard.STALL)
	equal(dropped.size(), 1, "dropped at the stall")
	equal(dropped[0][0], "workers")
	check(request.cancelled, "the request is cancelled")
	check(not guard.running("workers"), "the key is free again")
	check(guard.held("workers", 100.0 + PollGuard.STALL + 0.5), "the key pauses")
	check(not guard.held("workers", 100.0 + PollGuard.STALL + PollGuard.FIRST_PAUSE), "the pause ends")
	near(guard.failing_for(100.0 + PollGuard.STALL + 5.0), 5.0, 1e-6, "failing since the drop")


func test_a_slow_request_that_keeps_receiving_is_kept_until_the_longest_request() -> void:
	var guard := PollGuard.new()
	var request := FakeRequest.new()
	guard.begin("pending", request, 0.0)
	var now := 0.0
	while now + PollGuard.STALL < PollGuard.LONGEST_REQUEST:
		now += PollGuard.STALL - 1.0
		request.downloaded += 1000
		equal(guard.reap(now), [], "kept while bytes arrive at %s s" % now)
	now = PollGuard.LONGEST_REQUEST
	request.downloaded += 1000
	equal(guard.reap(now).size(), 1, "dropped at the longest request")


func test_failures_double_the_pause_up_to_the_cap_and_a_success_clears_it() -> void:
	var guard := PollGuard.new()
	var pauses := []
	var last := 0.0
	for i in 7:
		last = i * 100.0
		guard.begin("network", FakeRequest.new(), last)
		guard.finish("network", false, last)
		pauses.append(guard.pause_of("network"))
	equal(pauses, [1.0, 2.0, 4.0, 8.0, 16.0, 30.0, 30.0])
	check(guard.held("network", last + 29.0), "held during the longest pause")
	check(not guard.held("network", last + 31.0), "free after it")
	near(guard.retry_in(last + 20.0), 10.0, 1e-6, "retry in")
	near(guard.failing_for(last + 20.0), 620.0, 1e-6, "failing since the first failure")
	guard.begin("network", FakeRequest.new(), last + 31.0)
	guard.finish("network", true, last + 31.2)
	equal(guard.pause_of("network"), 0.0, "pause cleared")
	equal(guard.failing_for(last + 40.0), 0.0, "no longer failing")
	check(not guard.held("network", last + 31.3), "a quick answer leaves no hold")


func test_a_slow_answer_paces_the_next_try() -> void:
	var guard := PollGuard.new()
	guard.begin("pending", FakeRequest.new(), 0.0)
	guard.finish("pending", true, 4.0)
	check(guard.held("pending", 11.9), "held for twice the duration after the answer")
	check(not guard.held("pending", 12.1), "free afterwards")
	guard.begin("pending", FakeRequest.new(), 10.0)
	guard.finish("pending", true, 50.0)
	check(guard.held("pending", 50.0 + PollGuard.LONGEST_PAUSE - 0.1), "capped hold")
	check(not guard.held("pending", 50.0 + PollGuard.LONGEST_PAUSE + 0.1))


func test_a_reaped_request_no_longer_owns_its_key() -> void:
	var guard := PollGuard.new()
	var old := FakeRequest.new()
	guard.begin("caches", old, 0.0)
	guard.reap(PollGuard.STALL)
	var fresh := FakeRequest.new()
	guard.begin("caches", fresh, 20.0)
	check(not guard.owns("caches", old), "the dropped request is forgotten")
	check(guard.owns("caches", fresh), "the new request owns the key")
