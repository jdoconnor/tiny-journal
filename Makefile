PREFIX ?= /usr/local
all: bin/daily-edit
bin/daily-edit: src/DailyEdit.swift src/main.swift
	swiftc -O -o $@ $^ -framework Cocoa
# The test binary lives in bin/ because the editor looks for the `daily` script next to itself.
bin/daily-tests: src/DailyEdit.swift tests/main.swift
	swiftc -o $@ $^ -framework Cocoa
test: all bin/daily-tests
	bash tests/daily_test.sh
	bin/daily-tests
install: all
	ln -sf "$(CURDIR)/bin/daily" $(PREFIX)/bin/daily
	ln -sf "$(CURDIR)/bin/daily" $(PREFIX)/bin/tiny-journal
	ln -sf "$(CURDIR)/bin/daily-edit" $(PREFIX)/bin/daily-edit
clean:
	rm -f bin/daily-edit bin/daily-tests
.PHONY: all test install clean
