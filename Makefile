PREFIX ?= /usr
BIN = $(DESTDIR)$(PREFIX)/bin
DATA = $(DESTDIR)$(PREFIX)/share
QT_BIN ?= $(shell pkg-config --variable=bindir Qt6Core)
QT_TOOLS ?= $(shell pkg-config --variable=libexecdir Qt6Core)

.PHONY: build generate test install

build: generate
	CGO_ENABLED=1 go build -buildmode=pie -trimpath -ldflags '-s -w' -o build/bin/ryomanager .

generate: bridge_generated.moc resources_generated.cpp

bridge_generated.moc: qt.cpp
	$(QT_TOOLS)/moc $< -o $@

# Keep resources in the executable. A changed QML file also invalidates the
# Go build cache because the generated C++ source is part of this package.
resources_generated.cpp: $(shell find ui -type f -o -type d) build/appicon.png
	cd ui && $(QT_TOOLS)/rcc -project | sed '/<qresource>/a <file alias="appicon.png">../build/appicon.png</file>' | $(QT_TOOLS)/rcc -name manager -o ../$@ -

test: generate
	go test ./...
	QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software $(QT_BIN)/qmltestrunner -import ui/vendor/qml -input tests
	QML_XHR_ALLOW_FILE_READ=1 QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software LITHIC_DESIGN=material $(QT_BIN)/qmltestrunner -import ui/vendor/qml -input tests

install:
	install -Dm755 build/bin/ryomanager $(BIN)/ryomanager
	ln -sfn ryomanager $(BIN)/ryoku-manager
	install -Dm644 packaging/ryomanager.desktop $(DATA)/applications/ryomanager.desktop
	install -Dm644 build/appicon.png $(DATA)/icons/hicolor/512x512/apps/ryomanager.png
	install -Dm644 LICENSE $(DATA)/licenses/ryomanager/LICENSE
