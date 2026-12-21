PREFIX ?= $(HOME)
APPDIR ?= $(HOME)/Applications
APP = $(APPDIR)/Tiny Journal.app
SOURCES = src/Journal.swift src/Editor.swift
all: bin/daily
bin/daily: $(SOURCES) src/main.swift
	@mkdir -p bin
	swiftc -O -o $@ $^ -framework Cocoa
# The test binary lives in bin/ so it finds template.md the same way `daily` does.
bin/daily-tests: $(SOURCES) tests/main.swift
	@mkdir -p bin
	swiftc -o $@ $^ -framework Cocoa
test: all bin/daily-tests
	bash tests/daily_test.sh
	bin/daily-tests
# Installs the app, and links the `daily` and `tiny-journal` commands to the binary inside it.
install: all
	rm -rf "$(APP)"
	mkdir -p "$(APP)/Contents/MacOS" "$(APP)/Contents/Resources" "$(PREFIX)/bin"
	cp bin/daily "$(APP)/Contents/MacOS/daily"
	cp Info.plist "$(APP)/Contents/Info.plist"
	cp template.md "$(APP)/Contents/Resources/template.md"
	cp assets/AppIcon.icns "$(APP)/Contents/Resources/AppIcon.icns"
	codesign --force --sign - "$(APP)"
	ln -sf "$(APP)/Contents/MacOS/daily" "$(PREFIX)/bin/daily"
	ln -sf "$(APP)/Contents/MacOS/daily" "$(PREFIX)/bin/tiny-journal"
	@# drop the link to the old separate editor
	@if [ -L "$(PREFIX)/bin/daily-edit" ]; then rm "$(PREFIX)/bin/daily-edit"; fi
clean:
	rm -f bin/daily bin/daily-edit bin/daily-tests
.PHONY: all test install clean
