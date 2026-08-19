package main

import "core:fmt"
import "core:os"
import "core:strconv"
import "core:sync"
import "core:thread"

BUFFER_SIZE :: 8 * 1024 * 1024
MAX_STATIONS :: 10_000
TEMP_COUNT :: 1_999

Temp_Text :: struct {
	bytes: [6]byte,
	len:   int,
}

Shared :: struct {
	file:         ^os.File,
	stations:     []string,
	temperatures: [TEMP_COUNT]Temp_Text,
	next_offset:  i64,
}

Job :: struct {
	shared: ^Shared,
	rows:   u64,
	seed:   u64,
	failed: bool,
}

next_random :: #force_inline proc "contextless" (state: ^u64) -> u64 {
	x := state^
	x ~= x >> 12
	x ~= x << 25
	x ~= x >> 27
	state^ = x
	return x * 0x2545f4914f6cdd1d
}

flush :: proc(job: ^Job, buffer: []byte) -> bool {
	if len(buffer) == 0 {
		return true
	}
	offset := sync.atomic_add_explicit(&job.shared.next_offset, i64(len(buffer)), .Relaxed)
	written, err := os.write_at(job.shared.file, buffer, offset)
	if err != nil || written != len(buffer) {
		job.failed = true
		return false
	}
	return true
}

worker :: proc(data: rawptr) #no_bounds_check {
	job := cast(^Job)data
	buffer := make([]byte, BUFFER_SIZE)
	defer delete(buffer)

	position := 0
	state := job.seed
	station_count := u32(len(job.shared.stations))

	for _ in 0 ..< job.rows {
		random := next_random(&state)
		station := job.shared.stations[int(u32(random) % station_count)]
		temperature := &job.shared.temperatures[int(u32(random >> 32) % TEMP_COUNT)]
		line_size := len(station) + 1 + temperature.len

		if position + line_size > len(buffer) {
			if !flush(job, buffer[:position]) {
				return
			}
			position = 0
		}

		station_bytes := transmute([]byte)station
		copy(buffer[position:], station_bytes)
		position += len(station_bytes)
		buffer[position] = ';'
		position += 1
		copy(buffer[position:], temperature.bytes[:temperature.len])
		position += temperature.len
	}

	_ = flush(job, buffer[:position])
}

make_temperature_table :: proc(table: ^[TEMP_COUNT]Temp_Text) {
	for index in 0 ..< TEMP_COUNT {
		value := index - 999
		text := &table[index]
		position := 0
		if value < 0 {
			text.bytes[position] = '-'
			position += 1
			value = -value
		}
		whole := value / 10
		if whole >= 10 {
			text.bytes[position] = byte('0' + whole / 10)
			position += 1
		}
		text.bytes[position] = byte('0' + whole % 10)
		position += 1
		text.bytes[position] = '.'
		position += 1
		text.bytes[position] = byte('0' + value % 10)
		position += 1
		text.bytes[position] = '\n'
		position += 1
		text.len = position
	}
}

load_stations :: proc(path: string) -> (data: []byte, stations: [dynamic]string, ok: bool) {
	err: os.Error
	data, err = os.read_entire_file(path, context.allocator)
	if err != nil {
		fmt.eprintf("Could not read %s: %v\n", path, err)
		return
	}

	stations = make([dynamic]string, 0, MAX_STATIONS)
	start := 0
	for start < len(data) && len(stations) < MAX_STATIONS {
		end := start
		for end < len(data) && data[end] != '\n' {
			end += 1
		}
		line := data[start:end]
		if len(line) > 0 && line[len(line) - 1] == '\r' {
			line = line[:len(line) - 1]
		}
		if len(line) > 0 && line[0] != '#' {
			separator := 0
			for separator < len(line) && line[separator] != ';' {
				separator += 1
			}
			if separator > 0 && separator <= 100 {
				append(&stations, transmute(string)line[:separator])
			}
		}
		start = end + 1
	}
	ok = len(stations) > 0
	return
}

generate :: proc() {
	if len(os.args) < 2 || len(os.args) > 4 {
		fmt.eprintln("Usage: create_measurements_optimized <rows> [output-file] [threads]")
		fmt.eprintln("Example: ./create_measurements_optimized 1000000000 measurements_odin.txt")
		os.exit(1)
	}

	row_count, rows_ok := strconv.parse_u64(os.args[1])
	if !rows_ok || row_count == 0 {
		fmt.eprintln("rows must be a positive integer")
		os.exit(1)
	}

	output_path := "measurements_odin.txt"
	if len(os.args) >= 3 {
		output_path = os.args[2]
	}

	thread_count := min(max(os.get_processor_core_count(), 1), 32)
	if len(os.args) == 4 {
		parsed_threads, threads_ok := strconv.parse_u64(os.args[3])
		if !threads_ok || parsed_threads == 0 || parsed_threads > 256 {
			fmt.eprintln("threads must be between 1 and 256")
			os.exit(1)
		}
		thread_count = int(parsed_threads)
	}
	thread_count = min(thread_count, int(row_count))

	station_data, stations, stations_ok := load_stations("weather_stations_1brc.csv")
	if !stations_ok {
		if station_data != nil do delete(station_data)
		if stations != nil do delete(stations)
		os.exit(1)
	}
	defer delete(station_data)
	defer delete(stations)

	file, open_err := os.open(output_path, os.O_WRONLY | os.O_CREATE | os.O_TRUNC)
	if open_err != nil {
		fmt.eprintf("Could not create %s: %v\n", output_path, open_err)
		os.exit(1)
	}
	defer os.close(file)

	shared := Shared {
		file     = file,
		stations = stations[:],
	}
	make_temperature_table(&shared.temperatures)

	jobs := make([]Job, thread_count)
	threads := make([]^thread.Thread, thread_count)
	defer delete(jobs)
	defer delete(threads)

	base_rows := row_count / u64(thread_count)
	extra_rows := row_count % u64(thread_count)
	for index in 0 ..< thread_count {
		jobs[index] = Job {
			shared = &shared,
			rows   = base_rows + (index < int(extra_rows) ? 1 : 0),
			seed   = u64(0x9e3779b97f4a7c15) ~ (u64(index) + 1) * u64(0xd1b54a32d192ed03),
		}
		threads[index] = thread.create_and_start_with_data(rawptr(&jobs[index]), worker, context)
		if threads[index] == nil {
			fmt.eprintf("Could not start worker %d\n", index)
			os.exit(1)
		}
	}

	failed := false
	for index in 0 ..< thread_count {
		thread.join(threads[index])
		thread.destroy(threads[index])
		failed = failed || jobs[index].failed
	}

	if failed {
		fmt.eprintln("Generation failed while writing the output file")
		os.exit(1)
	}
	if truncate_err := os.truncate(file, shared.next_offset); truncate_err != nil {
		fmt.eprintf("Could not finalize output size: %v\n", truncate_err)
		os.exit(1)
	}

	fmt.printf(
		"Wrote %d rows (%d bytes) to %s using %d threads\n",
		row_count,
		shared.next_offset,
		output_path,
		thread_count,
	)
}
