module main

struct RingBuffer[T] {
mut:
	items []T
	head  int
	tail  int
	count int
}

fn new_ring_buffer[T](capacity int) !RingBuffer[T] {
	if capacity <= 0 {
		return error('capacity must be positive')
	}
	return RingBuffer[T]{
		items: []T{len: capacity}
	}
}

fn (rb RingBuffer[T]) len() int {
	return rb.count
}

fn (rb RingBuffer[T]) cap() int {
	return rb.items.len
}

fn (mut rb RingBuffer[T]) push(value T) {
	if rb.count == rb.items.len {
		rb.head = (rb.head + 1) % rb.items.len
	} else {
		rb.count++
	}
	rb.items[rb.tail] = value
	rb.tail = (rb.tail + 1) % rb.items.len
}

fn (mut rb RingBuffer[T]) pop() ?T {
	if rb.count == 0 {
		return none
	}
	value := rb.items[rb.head]
	rb.head = (rb.head + 1) % rb.items.len
	rb.count--
	return value
}

fn (rb RingBuffer[T]) to_array() []T {
	mut out := []T{cap: rb.count}
	for i in 0 .. rb.count {
		out << rb.items[(rb.head + i) % rb.items.len]
	}
	return out
}
