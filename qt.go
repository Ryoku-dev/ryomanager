package main

/*
#cgo pkg-config: Qt6Core Qt6Gui Qt6Qml Qt6Quick Qt6DBus
#cgo CXXFLAGS: -std=c++17
#include <stdlib.h>
int runQt(char *page, char *translations);
void postReply(int id, char *json, char *error);
void postEvent(char *name, char *json);
*/
import "C"

import (
	"context"
	"encoding/json"
	"unsafe"

	"github.com/aethctl/ryomanager/i18n"
)

var window struct {
	app     *App
	methods map[string]any
	cancel  context.CancelFunc
	ready   chan struct{}
}

func runWindow(page string) int {
	window.app = NewApp()
	window.app.page = page
	window.methods = uiMethods(window.app)
	start := C.CString(page)
	defer C.free(unsafe.Pointer(start))
	// an empty catalog marshals to {}, which leaves every string as written
	table, _ := json.Marshal(i18n.Table())
	translations := C.CString(string(table))
	defer C.free(unsafe.Pointer(translations))
	status := C.runQt(start, translations)
	if window.cancel != nil {
		window.cancel()
		<-window.ready
		window.app.shutdown(window.app.ctx)
	}
	return int(status)
}

// Only the primary instance starts recording and watching devices.
//
//export goStartup
func goStartup() {
	ctx, cancel := context.WithCancel(context.Background())
	window.cancel = cancel
	// Let Qt paint while SQLite opens and trims old samples.
	window.ready = make(chan struct{})
	go func() {
		defer close(window.ready)
		window.app.startup(ctx)
	}()
}

//export goCall
func goCall(id C.int, method, args *C.char) {
	name, input := C.GoString(method), C.GoString(args)
	go func() {
		<-window.ready
		data, err := invokeUI(window.methods, name, input)
		var message string
		if err != nil {
			message = readable(err)
		}
		withStrings(string(data), message, func(body, problem *C.char) {
			C.postReply(id, body, problem)
		})
	}()
}

func withStrings(a, b string, use func(*C.char, *C.char)) {
	x, y := C.CString(a), C.CString(b)
	defer C.free(unsafe.Pointer(x))
	defer C.free(unsafe.Pointer(y))
	use(x, y)
}

func emitEvent(name string, value any) {
	if data, err := json.Marshal(value); err == nil {
		withStrings(name, string(data), func(event, body *C.char) {
			C.postEvent(event, body)
		})
	}
}
