package main

import (
	"bytes"
	"encoding/base64"
	"encoding/hex"
	"image"
	"image/color"
	"image/jpeg"
	"image/png"
	"io"
	"os"
	"path/filepath"
)

// Plate reads only the two credited Hub photographs. Missing art is optional.
func (a *App) Plate(about bool, width int, ink string) string {
	if width < 1 || width > 512 || len(ink) != 7 || ink[0] != '#' {
		return ""
	}
	rgb, err := hex.DecodeString(ink[1:])
	if err != nil {
		return ""
	}
	name := "constantine-hand.jpg"
	if about {
		name = "farnese-atlas.jpg"
	}
	config, _ := os.UserConfigDir()
	for _, root := range []string{config, "/usr/share/ryoku/config"} {
		if root == "" {
			continue
		}
		f, err := os.Open(filepath.Join(root, "quickshell", "hub", "art", "plates", name))
		if err != nil {
			continue
		}
		data, err := io.ReadAll(io.LimitReader(f, 512<<10))
		f.Close()
		if err != nil {
			continue
		}
		meta, err := jpeg.DecodeConfig(bytes.NewReader(data))
		if err != nil || meta.Width > 2048 || meta.Height > 2048 {
			continue
		}
		src, err := jpeg.Decode(bytes.NewReader(data))
		if err != nil {
			continue
		}
		plate := engrave(src, width, color.RGBA{rgb[0], rgb[1], rgb[2], 255})
		var buf bytes.Buffer
		if png.Encode(&buf, plate) == nil {
			return "data:image/png;base64," + base64.StdEncoding.EncodeToString(buf.Bytes())
		}
	}
	return ""
}

// Same centre crop and Bayer thresholds as Hub's plate.frag, without a GPU.
func engrave(src image.Image, width int, ink color.RGBA) *image.Paletted {
	bayer := [16]int{0, 8, 2, 10, 12, 4, 14, 6, 3, 11, 1, 9, 15, 7, 13, 5}
	height := (width*5 + 4) / 8
	bounds := src.Bounds()
	w, h := bounds.Dx(), bounds.Dy()
	cw, ch := min(w, h*width/height), min(h, w*height/width)
	x0, y0 := bounds.Min.X+(w-cw)/2, bounds.Min.Y+(h-ch)/2
	out := image.NewPaletted(image.Rect(0, 0, width, height), color.Palette{color.Transparent, ink})
	for y := range height {
		for x := range width {
			grey := color.GrayModel.Convert(src.At(x0+x*cw/width, y0+y*ch/height)).(color.Gray)
			if int(grey.Y) >= bayer[(y%4)*4+x%4]*16+8 {
				out.SetColorIndex(x, y, 1)
			}
		}
	}
	return out
}
