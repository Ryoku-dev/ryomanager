package main

import (
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"testing"
)

// The catalog's extractor does not read .js files: a word translated there stays
// English unless Words.qml lists it too.
func TestScriptWordsAreListed(t *testing.T) {
	list, err := os.ReadFile("ui/Words.qml")
	if err != nil {
		t.Fatal(err)
	}
	scripts, _ := filepath.Glob("ui/*.js")
	word := regexp.MustCompile(`(?:\bN|Lithic\.tr)\(("(?:[^"\\\n]|\\.)*")\)`)
	for _, path := range scripts {
		source, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		for _, m := range word.FindAllStringSubmatch(string(source), -1) {
			if !strings.Contains(string(list), "Lithic.tr("+m[1]+")") {
				t.Errorf("%s: add Lithic.tr(%s) to ui/Words.qml", path, m[1])
			}
		}
	}
}

// A method name that got translated answers "unknown action" in the window.
func TestBackendMethodNamesAreNotTranslated(t *testing.T) {
	views, _ := filepath.Glob("ui/*.qml")
	wrapped := regexp.MustCompile(`manager\.call\([^,\n]*Lithic\.tr\(`)
	for _, path := range views {
		source, err := os.ReadFile(path)
		if err != nil {
			t.Fatal(err)
		}
		if found := wrapped.Find(source); found != nil {
			t.Errorf("%s: %s", path, found)
		}
	}
}
