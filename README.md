# Odin 1BRC

An Odin implementation of the [One Billion Row Challenge](https://github.com/gunnarmorling/1brc). 

The program reads rows in `station;temperature` format and prints the minimum, mean, and maximum temperature for each weather station.

## Run

```sh
odin build . -o:speed
./odin_1brc measurements.txt
```

Generate a dataset with the optimized Odin generator:

```sh
odin build create_measurements_optimized.odin -file -o:aggressive -microarch:native -no-bounds-check -out:create_measurements_optimized
./create_measurements_optimized 1000000000 measurements_odin.txt
```

## Profile

```sh
make install-samply
make profile -- measurements_profile.txt
```

Run `make help` to see the other profiling commands.

## Progress tags

I use Git tags as optimization checkpoints. `v1` captures the first working version; later tags such as `v2`, `v3`, and so on will mark meaningful performance improvements.

```sh
git tag --list
git show v1
```

## Results by tags

| Tag | Real | User | System |
| --- | ---: | ---: | ---: |
| `v1` | 128.58 s | 122.43 s | 5.37 s |
