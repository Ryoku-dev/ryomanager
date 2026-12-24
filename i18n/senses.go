package i18n

// Words this app means differently from the shared catalog's plain entry. The
// part after the \u0004 names the sense; it is never shown.
var senses = map[string]string{
	"Background": "Background\u0004processes",
	"Format":     "Format\u0004drive",
	"Full":       "Full\u0004battery",
	"Hotspot":    "Hotspot\u0004temperature",
	"Resize":     "Resize\u0004volume",
	"Send":       "Send\u0004network",
	"Start":      "Start\u0004run",
	"Suspend":    "Suspend\u0004process",
	"Swap":       "Swap\u0004memory",
}
