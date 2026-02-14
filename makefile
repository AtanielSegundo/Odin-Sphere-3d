release_flags := -o:aggressive -microarch:native
debug_flags   := -debug -o:none

target  ?= _debug

ifeq ($(target),_release)
    build_flags = $(release_flags)
    backend     = -subsystem:windows
else
    build_flags = $(debug_flags)
    backend     = 
endif

.PHONY: build run clean

build:
	@echo "[BUILD] Mode: $(target)"
	odin build src $(build_flags) $(backend) -out:build/sphere.exe

run: build
	./build/sphere.exe

clean:
	@if exist build rmdir /s /q build