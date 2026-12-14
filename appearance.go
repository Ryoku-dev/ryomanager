package main

import (
	"encoding/json"
	"io"
	"os"
	"path/filepath"
	"regexp"
	"strings"
)

var appearanceColour = regexp.MustCompile("^#[0-9a-fA-F]{6}$")

func appearanceObject(path string) map[string]any {
	f, err := os.Open(path)
	if err != nil {
		return nil
	}
	defer f.Close()
	b, err := io.ReadAll(io.LimitReader(f, 1<<20))
	if err != nil {
		return nil
	}
	var data map[string]any
	if json.Unmarshal(b, &data) != nil {
		return nil
	}
	return data
}

func appearanceMap(value any) map[string]any {
	result, _ := value.(map[string]any)
	return result
}

func appearanceRoles(value map[string]any) map[string]string {
	result := map[string]string{}
	for _, key := range strings.Fields("surface surfaceDim surfaceBright surfaceContainerLowest surfaceContainerLow surfaceContainer surfaceContainerHigh surfaceContainerHighest onSurface onSurfaceVariant outline outlineVariant primary onPrimary tertiary onTertiary primaryContainer onPrimaryContainer secondary secondaryContainer onSecondaryContainer onSecondary tertiaryContainer onTertiaryContainer inverseSurface inverseOnSurface inversePrimary scrim error onError errorContainer onErrorContainer") {
		if color, ok := value[key].(string); ok && appearanceColour.MatchString(color) {
			result[key] = color
		}
	}
	return result
}

// Appearance exposes only the desktop's visual choices, not its configuration files.
func (a *App) Appearance() string {
	config, _ := os.UserConfigDir()
	cache, _ := os.UserCacheDir()
	return readAppearance(config, cache)
}

func readAppearance(config, cache string) string {
	shell := appearanceObject(filepath.Join(config, "ryoku", "shell.json"))
	theme := appearanceMap(shell["theme"])
	motion := appearanceMap(theme["motion"])
	matugen := appearanceObject(filepath.Join(config, "ryoku", "matugen.json"))
	preferences := appearanceObject(filepath.Join(config, "ryoku", "theme.json"))
	roles := appearanceRoles(appearanceObject(filepath.Join(cache, "ryoku", "colors.json")))
	source := "wallpaper"
	if preferences["followWallpaper"] == false {
		roles = map[string]string{}
	}
	if fixed := appearanceRoles(appearanceMap(shell["themePalette"])); len(fixed) != 0 {
		for key, value := range fixed {
			roles[key] = value
		}
		source = "scheme"
	}
	if len(roles) == 0 {
		source = "signature"
	}
	result := map[string]any{
		"design": theme["design"], "colours": theme["colours"],
		"distroIcon": distroMark(),
		"contrast":   theme["contrast"], "tint": theme["tint"],
		"reduce": motion["reduce"] == true, "gloss": shell["showJapaneseGloss"] != false,
		"mode": matugen["mode"], "palette": map[string]any{"source": source, "roles": roles},
	}
	if design := os.Getenv("LITHIC_DESIGN"); design == "lithic" || design == "material" || design == "adwaita" || design == "fluent" {
		result["design"] = design
	}
	if mode := os.Getenv("LITHIC_MODE"); mode == "dark" || mode == "light" {
		result["mode"] = mode
		result["colours"] = "ryoku"
	} else if mode == "follow" {
		result["colours"] = "wallpaper"
	}
	raw, _ := json.Marshal(result)
	return string(raw)
}
