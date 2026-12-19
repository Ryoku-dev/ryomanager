package main

import (
	"os"
	"regexp"
	"testing"
)

// Forcing the software renderer smeared Lithic shapes over the page header
// while scrolling: Qt's software path paints a Shape with no clip once it
// leaves a clipped Flickable, and nothing repaints the header (issue #8).
// Software stays opt-in through QT_QUICK_BACKEND=software, which Qt reads itself.
func TestSoftwareRendererStaysOptIn(t *testing.T) {
	source, err := os.ReadFile("qt.cpp")
	if err != nil {
		t.Fatal(err)
	}
	forced := regexp.MustCompile(`setGraphicsApi\s*\(\s*QSGRendererInterface::Software`)
	if forced.Match(source) {
		t.Error("qt.cpp forces the software renderer by default again; leave the choice to Qt and QT_QUICK_BACKEND")
	}
}
