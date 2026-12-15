.pragma library

function bytes(n) {
    if (!Number.isFinite(n)) return "—"
    const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"]
    let i = 0
    while (Math.abs(n) >= 1024 && i < units.length - 1) {
        n /= 1024
        ++i
    }
    return n.toFixed(i && Math.abs(n) < 100 ? 1 : 0) + " " + units[i]
}

function rate(n) { return Number.isFinite(n) ? bytes(n) + "/s" : "—" }
function percent(n) { return Number.isFinite(n) ? n.toFixed(1) + "%" : "—" }
function number(n) { return Number.isFinite(n) ? n.toLocaleString(Qt.locale(), "f", 0) : "—" }
function time(ms) { return ms ? Qt.formatDateTime(new Date(ms), "dd MMM yyyy  hh:mm:ss") : "—" }

function duration(n) {
    if (!Number.isFinite(n) || n < 0) return "—"
    const days = Math.floor(n / 86400)
    const hours = Math.floor(n / 3600) % 24
    const minutes = Math.floor(n / 60) % 60
    if (days) return days + "d " + hours + "h"
    if (hours) return hours + "h " + minutes + "m"
    return (minutes ? minutes + "m " : "") + Math.floor(n % 60) + "s"
}
