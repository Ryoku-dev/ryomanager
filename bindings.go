package main

import (
	"encoding/json"
	"errors"
	"fmt"
	"reflect"
)

// Only the embedded UI can call these methods. Keep the exposed surface
// explicit even when new exported Go methods are added for the CLI.
func uiMethods(a *App) map[string]any {
	return map[string]any{
		"Activity":            a.Activity,
		"AppData":             a.AppData,
		"AppIcon":             a.AppIcon,
		"AppJob":              a.AppJob,
		"AppNeeds":            a.AppNeeds,
		"Applications":        a.Applications,
		"BlockAddress":        a.BlockAddress,
		"Blocked":             a.Blocked,
		"CancelAppChange":     a.CancelAppChange,
		"CancelScan":          a.CancelScan,
		"ChangeApp":           a.ChangeApp,
		"ChangeDisk":          a.ChangeDisk,
		"CheckUpdate":         a.CheckUpdate,
		"ClearAppCache":       a.ClearAppCache,
		"ClearHistory":        a.ClearHistory,
		"ConnectionProgram":   a.ConnectionProgram,
		"Connections":         a.Connections,
		"CutConnection":       a.CutConnection,
		"Disks":               a.Disks,
		"EmptyTrash":          a.EmptyTrash,
		"EndGroup":            a.EndGroup,
		"EndProcess":          a.EndProcess,
		"ExportHistory":       a.ExportHistory,
		"FileUsers":           a.FileUsers,
		"History":             a.History,
		"HourlyPeaks":         a.HourlyPeaks,
		"InstalledIcon":       a.InstalledIcon,
		"InspectFrame":        a.InspectFrame,
		"LaunchChoices":       a.LaunchChoices,
		"LookUpAddress":       a.LookUpAddress,
		"ManageService":       a.ManageService,
		"OpenFolder":          a.OpenFolder,
		"OpenLocation":        a.OpenLocation,
		"OpenScan":            a.OpenScan,
		"OpenStore":           a.OpenStore,
		"OpenSettings":        a.OpenSettings,
		"Plate":               a.Plate,
		"Power":               a.Power,
		"ProcessDetail":       a.ProcessDetail,
		"RecordHistory":       a.RecordHistory,
		"SaveStartupCommands": a.SaveStartupCommands,
		"SaveVariables":       a.SaveVariables,
		"RescanApplications":  a.RescanApplications,
		"ScanFolder":          a.ScanFolder,
		"Services":            a.Services,
		"SetAutostart":        a.SetAutostart,
		"SetChargeLimit":      a.SetChargeLimit,
		"SetPowerProfile":     a.SetPowerProfile,
		"SetPriority":         a.SetPriority,
		"SignalProcess":       a.SignalProcess,
		"Snapshot":            a.Snapshot,
		"StartupApps":         a.StartupApps,
		"Trash":               a.Trash,
		"TrashItem":           a.TrashItem,
		"UnblockAddress":      a.UnblockAddress,
		"Update":              a.Update,
		"Version":             a.Version,
	}
}

func invokeUI(methods map[string]any, name, input string) ([]byte, error) {
	method, ok := methods[name]
	if !ok {
		return nil, errors.New("unknown action")
	}
	fn := reflect.ValueOf(method)
	var args []json.RawMessage
	if err := json.Unmarshal([]byte(input), &args); err != nil || len(args) != fn.Type().NumIn() {
		return nil, fmt.Errorf("invalid arguments for %s", name)
	}
	values := make([]reflect.Value, len(args))
	for i, arg := range args {
		v := reflect.New(fn.Type().In(i))
		if string(arg) == "null" || json.Unmarshal(arg, v.Interface()) != nil {
			return nil, fmt.Errorf("invalid argument %d for %s", i+1, name)
		}
		values[i] = v.Elem()
	}
	out := fn.Call(values)
	if n := len(out); n > 0 && out[n-1].Type() == reflect.TypeFor[error]() {
		if !out[n-1].IsNil() {
			return nil, out[n-1].Interface().(error)
		}
		out = out[:n-1]
	}
	if len(out) == 0 {
		return []byte("null"), nil
	}
	return json.Marshal(out[0].Interface())
}
