package main

import "core:bufio"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

main :: proc() {
	// see if the user passed an arg
	filename := "measurements.txt"
	if len(os.args) > 1 {
		filename = os.args[1]
		fmt.printf("Using user provided file: %s\n", filename)
	}
	cwd, wd_error := os.get_working_directory(context.allocator)
	if wd_error != nil {
		fmt.eprintln("Could not get working dir: %v\n", wd_error)
		os.exit(1)
	}
	defer delete(cwd)

	f, f_open_err := os.open(filename)
	if f_open_err != nil {
		fmt.eprintf("Could not open file: %v\n", f_open_err)
		os.exit(1)
	}
	defer os.close(f)

	file_stream := os.to_stream(f)

	buffer: [4096]byte
	reader: bufio.Reader
	bufio.reader_init_with_buf(&reader, file_stream, buffer[:])

	City :: struct {
		min:   f64,
		max:   f64,
		count: f64,
		sum:   f64,
	}
	// Allocation
	cities := make(map[string]City)

	for {
		line, line_err := bufio.reader_read_string(&reader, '\n')
		if line_err != nil {
			if line_err == .EOF {
				// reach the end
				break
			}
			fmt.eprintf("Error reading file: %v\n", line_err)
			os.exit(1)
		}

		if len(line) > 0 {
			parts, err := strings.split(line, ";")
			if err != nil {
				fmt.eprintln(err)
				os.exit(1)
			}
			if len(parts) != 2 {
				fmt.eprintf("Did not get two parts: %v\n", parts)
				os.exit(1)
			}
			city_name := parts[0]
			i_val, _ := strconv.parse_f64(parts[1])
			temp := f64(i_val)

			if city_name in cities {
				stats := cities[city_name]
				stats.min = min(stats.min, temp)
				stats.max = max(stats.max, temp)
				stats.count += 1
				stats.sum += temp
				cities[city_name] = stats
			} else {
				stored_name, err := strings.clone(city_name)
				if err != nil {
					fmt.eprintln(err)
					os.exit(1)
				}
				city := City {
					min   = temp,
					max   = temp,
					count = 1,
					sum   = temp,
				}
				cities[stored_name] = city
			}
			delete(parts)
			delete(line)
		}
	}

	for city_name, city in cities {
		fmt.printf("%s=%.1f/%.1f/%.1f", city_name, city.min, city.sum / city.count, city.max)
	}

	// release stuff
	for city_name in cities {
		delete(city_name)
	}
	delete(cities)
	free_all(context.temp_allocator)
}
