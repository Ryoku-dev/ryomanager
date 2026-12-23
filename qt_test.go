package main

import (
	"os"
	"regexp"
	"strings"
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

// Qt took a 16-bit surface when no depth was asked for: dark tones turned green and banded.
func TestWindowAsksForEightBitColour(t *testing.T) {
	source, err := os.ReadFile("qt.cpp")
	if err != nil {
		t.Fatal(err)
	}
	format := strings.Index(string(source), "QSurfaceFormat::setDefaultFormat(format)")
	app := strings.Index(string(source), "QGuiApplication app(")
	if format < 0 || app < format || !strings.Contains(string(source), "setGreenBufferSize(8)") {
		t.Fatal("the window must ask for 8-bit colour before the application starts")
	}
}
