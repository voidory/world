class_name Perf
## Where a frame's time goes, for the F3 overlay. A system notes its own
## main-thread work each frame (`var t := Perf.begin()` ... `Perf.note("x",
## t)`); the overlay reads and clears the notes once a frame.

## key -> microseconds this frame.
static var _frame := {}
## Worker-thread work finished since the overlay last looked: key -> [ms, count].
static var _workers := {}
static var _lock := Mutex.new()


static func begin() -> int:
	return Time.get_ticks_usec()


static func note(key: String, since: int) -> void:
	_frame[key] = int(_frame.get(key, 0)) + Time.get_ticks_usec() - since


## Work done off the main thread (safe from any thread).
static func note_worker(key: String, ms: float) -> void:
	_lock.lock()
	var a: Array = _workers.get(key, [0.0, 0])
	a[0] += ms
	a[1] += 1
	_workers[key] = a
	_lock.unlock()


static func take_frame() -> Dictionary:
	var r := _frame
	_frame = {}
	return r


static func take_workers() -> Dictionary:
	_lock.lock()
	var r := _workers
	_workers = {}
	_lock.unlock()
	return r
