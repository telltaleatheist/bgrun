# macOS only: builds the injected shim and the window-list helper into build/.
CC ?= clang
SDL3 := $(shell brew --prefix sdl3 2>/dev/null)
all: build/libbgrun.dylib build/bgrun-winlist build/sdltest

build:
	mkdir -p build

build/libbgrun.dylib: src/shim.m | build
	$(CC) -dynamiclib -fobjc-arc -O1 -arch arm64 -arch x86_64 -framework AppKit -framework CoreGraphics \
	  -framework AudioToolbox -framework CoreAudio -o $@ $<

build/bgrun-winlist: src/winlist.m | build
	$(CC) -fobjc-arc -O1 -framework Foundation -framework CoreGraphics -o $@ $<

build/sdltest: tests/sdltest.c | build
	$(CC) -O1 -I$(SDL3)/include -L$(SDL3)/lib -lSDL3 -Wl,-rpath,$(SDL3)/lib -o $@ $<

clean:
	rm -rf build
.PHONY: all clean
