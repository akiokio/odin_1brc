PROFILE_BIN := odin_1brc_profile
RUN_BIN := odin_1brc
PROFILE_OUTPUT := profile-output.txt
TRACE_OUTPUT := odin_1brc.trace
COMMAND_TARGETS := profile profile-xcode run
POSITIONAL_ARGS := $(filter-out $(COMMAND_TARGETS),$(MAKECMDGOALS))
PROFILE_ARGS ?= $(POSITIONAL_ARGS)
RUN_ARGS ?= $(POSITIONAL_ARGS)

ifneq ($(filter $(COMMAND_TARGETS),$(MAKECMDGOALS)),)
$(foreach arg,$(POSITIONAL_ARGS),$(eval $(arg):;@:))
endif

.PHONY: help run-build run install-samply profile-build profile profile-xcode open-trace

help:
	@echo "make run -- FILE           Build the fastest version and time it with FILE"
	@echo "make install-samply  Install the Samply profiler"
	@echo "make profile-build   Build optimized Odin binary with debug symbols"
	@echo "make profile -- FILE       Build and profile FILE with Samply"
	@echo "make profile-xcode -- FILE Build and profile FILE with Xcode"
	@echo "make open-trace      Open the recorded Xcode trace"

run-build:
	odin build . -out:$(RUN_BIN) -o:aggressive -microarch:native -no-bounds-check

run: run-build
	/usr/bin/time ./$(RUN_BIN) $(RUN_ARGS)

install-samply:
	curl --proto '=https' --tlsv1.2 -LsSf \
		https://github.com/mstange/samply/releases/download/samply-v0.13.1/samply-installer.sh | sh

profile-build:
	odin build . -out:$(PROFILE_BIN) -o:speed -debug -microarch:native

profile: profile-build
	samply record ./$(PROFILE_BIN) $(PROFILE_ARGS) > $(PROFILE_OUTPUT)

profile-xcode: profile-build
	xctrace record --template 'Time Profiler' --output $(TRACE_OUTPUT) --launch -- ./$(PROFILE_BIN) $(PROFILE_ARGS)

open-trace:
	open $(TRACE_OUTPUT)
