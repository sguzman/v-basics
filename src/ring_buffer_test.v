module main

fn test_ring_buffer_push_pop() {
	mut rb := new_ring_buffer[int](3) or { panic(err) }
	assert rb.cap() == 3
	assert rb.len() == 0
	assert rb.pop() == none

	rb.push(1)
	rb.push(2)
	rb.push(3)
	assert rb.to_array() == [1, 2, 3]

	// Overwrites oldest value when full.
	rb.push(4)
	assert rb.len() == 3
	assert rb.to_array() == [2, 3, 4]
	assert rb.pop() or { panic(err) } == 2
	assert rb.pop() or { panic(err) } == 3
	assert rb.pop() or { panic(err) } == 4
	assert rb.pop() == none
}

fn test_ring_buffer_rejects_invalid_capacity() {
	if _ := new_ring_buffer[int](0) {
		assert false, 'expected error for zero capacity'
	}
}
