module main

fn main() {
	mut rb := new_ring_buffer[int](3) or { panic(err) }
	for value in [10, 20, 30, 40] {
		rb.push(value)
	}
	println('v-basics ring buffer: ${rb.to_array()}')
}
