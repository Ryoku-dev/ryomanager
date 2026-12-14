PREFIX ?= /usr
BIN = $(DESTDIR)$(PREFIX)/bin
DATA = $(DESTDIR)$(PREFIX)/share

.PHONY: build install

# the release archive carries the built frontend and vendor/, so this needs no network
build: frontend/dist/index.html
	CGO_ENABLED=1 go build -buildmode=pie -trimpath -tags desktop,production,webkit2_41 \
		-ldflags '-s -w' -o build/bin/ryomanager .

frontend/dist/index.html:
	npm --prefix frontend ci
	npm --prefix frontend run build

install:
	install -Dm755 build/bin/ryomanager $(BIN)/ryomanager
	ln -sfn ryomanager $(BIN)/ryoku-manager
	install -Dm644 packaging/ryomanager.desktop $(DATA)/applications/ryomanager.desktop
	install -Dm644 build/appicon.png $(DATA)/icons/hicolor/512x512/apps/ryomanager.png
	install -Dm644 LICENSE $(DATA)/licenses/ryomanager/LICENSE
