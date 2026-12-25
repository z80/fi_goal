class_name Worker
extends Node
## Runs heavy calculations on one background thread. Each slot keeps only its newest waiting request.
## Work that has started is finished and shown, so the picture keeps moving while a handle is dragged.

var _thread := Thread.new()
var _lock := Mutex.new()
var _wake := Semaphore.new()
var _waiting := {}
var _stopping := false


func _ready() -> void:
	_thread.start(_work)


func submit(slot: String, job: Callable, done: Callable) -> void:
	_lock.lock()
	_waiting[slot] = [job, done]
	_lock.unlock()
	_wake.post()


func _work() -> void:
	while true:
		_wake.wait()
		_lock.lock()
		var stop := _stopping
		var slots := _waiting.keys()
		var entry: Array = []
		if not slots.is_empty():
			entry = _waiting[slots[0]]
			_waiting.erase(slots[0])
		_lock.unlock()
		if stop:
			return
		if entry.is_empty():
			continue
		var result: Variant = entry[0].call()
		_deliver.call_deferred(entry[1], result)


func _deliver(done: Callable, result: Variant) -> void:
	if done.is_valid():
		done.call(result)


func _exit_tree() -> void:
	_lock.lock()
	_stopping = true
	_lock.unlock()
	_wake.post()
	_thread.wait_to_finish()
