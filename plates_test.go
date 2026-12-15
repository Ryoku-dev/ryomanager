package main

import (
	"bytes"
	"encoding/base64"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestPlateUsesHubArtAndRequestedInk(t *testing.T) {
	config := t.TempDir()
	t.Setenv("XDG_CONFIG_HOME", config)
	dir := filepath.Join(config, "quickshell", "hub", "art", "plates")
	if err := os.MkdirAll(dir, 0700); err != nil {
		t.Fatal(err)
	}
	picture := image.NewGray(image.Rect(0, 0, 32, 20))
	for i := range picture.Pix {
		picture.Pix[i] = 128
	}
	var fixture bytes.Buffer
	if err := jpeg.Encode(&fixture, picture, nil); err != nil {
		t.Fatal(err)
	}
	if err := os.WriteFile(filepath.Join(dir, "constantine-hand.jpg"), fixture.Bytes(), 0600); err != nil {
		t.Fatal(err)
	}
	a := &App{}
	if a.Plate(false, 0, "#114477") != "" || a.Plate(true, 7000, "#114477") != "" || a.Plate(false, 32, "bad ink") != "" {
		t.Fatal("invalid plate request accepted")
	}
	encoded := a.Plate(false, 32, "#114477")
	data, err := base64.StdEncoding.DecodeString(strings.TrimPrefix(encoded, "data:image/png;base64,"))
	if err != nil {
		t.Fatal(err)
	}
	got, err := png.Decode(bytes.NewReader(data))
	if err != nil {
		t.Fatal(err)
	}
	if got.Bounds() != picture.Bounds() {
		t.Fatal(got.Bounds())
	}
	// Half-tone grey must light exactly eight pixels in each 4x4 Bayer cell.
	dots := 0
	for i := range 16 {
		p := color.RGBAModel.Convert(got.At(i%4, i/4)).(color.RGBA)
		if p.A == 0 {
			continue
		}
		if p != (color.RGBA{17, 68, 119, 255}) {
			t.Fatalf("wrong ink: %v", p)
		}
		dots++
	}
	if dots != 8 {
		t.Fatalf("got %d dots, want 8", dots)
	}
}
