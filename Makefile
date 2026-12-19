PREFIX ?= /usr/local
all: bin/daily-edit
bin/daily-edit: src/DailyEdit.swift
	swiftc -O -o $@ $< -framework Cocoa
install: all
	ln -sf "$(CURDIR)/bin/daily" $(PREFIX)/bin/daily
	ln -sf "$(CURDIR)/bin/daily" $(PREFIX)/bin/tiny-journal
	ln -sf "$(CURDIR)/bin/daily-edit" $(PREFIX)/bin/daily-edit
clean:
	rm -f bin/daily-edit
.PHONY: all install clean
