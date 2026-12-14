//go:build dev || production

// WebKitGTK and GTK3 both hold a window to 60 frames a second where the panel
// can show more. These two functions are defined in the program, so the
// libraries resolve to them here instead of their own copies. When either is
// not picked up the window simply runs at 60 as before.
#include <drm/drm.h>
#include <drm/drm_mode.h>
#include <errno.h>
#include <glib.h>
#include <stdint.h>
#include <sys/ioctl.h>
#include <time.h>

static int drm_ioctl(int fd, unsigned long request, void *data) {
    int result;
    do {
        result = ioctl(fd, request, data);
    } while (result == -1 && (errno == EINTR || errno == EAGAIN));
    return result;
}

// The refresh rate of the screen a wait was asked for, 60 when it is unknown.
static long refresh_rate(int fd, uint32_t type) {
    uint32_t screens[32];
    struct drm_mode_card_res resources = {
        .crtc_id_ptr = (uintptr_t)screens,
        .count_crtcs = G_N_ELEMENTS(screens),
    };
    unsigned index = (type & _DRM_VBLANK_HIGH_CRTC_MASK) >> _DRM_VBLANK_HIGH_CRTC_SHIFT;
    if (index == 0 && (type & _DRM_VBLANK_SECONDARY))
        index = 1;
    if (drm_ioctl(fd, DRM_IOCTL_MODE_GETRESOURCES, &resources) || index >= resources.count_crtcs || index >= G_N_ELEMENTS(screens))
        return 60;
    struct drm_mode_crtc screen = {.crtc_id = screens[index]};
    if (drm_ioctl(fd, DRM_IOCTL_MODE_GETCRTC, &screen) || !screen.mode_valid || screen.mode.vrefresh < 24)
        return 60;
    return screen.mode.vrefresh;
}

// NVIDIA's driver refuses this wait, and WebKit then falls back to a 60 Hz
// timer. Wait for the next refresh on the clock instead.
int drmWaitVBlank(int fd, union drm_wait_vblank *wait) {
    static _Thread_local long rate, age;
    if (drm_ioctl(fd, DRM_IOCTL_WAIT_VBLANK, wait) == 0)
        return 0;
    if (wait->request.sequence == 0)
        return 0; // a capability check, not a wait
    if (rate == 0 || ++age > rate * 2) {
        rate = refresh_rate(fd, wait->request.type);
        age = 0;
    }
    int64_t period = 1000000000LL / rate;
    struct timespec now;
    clock_gettime(CLOCK_MONOTONIC, &now);
    int64_t next = ((now.tv_sec * 1000000000LL + now.tv_nsec) / period + 1) * period;
    struct timespec until = {next / 1000000000LL, next % 1000000000LL};
    while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &until, NULL) == EINTR) {
    }
    return 0;
}

// GTK delays each repaint to its own 60 Hz clock. The compositor already says
// when the next frame is wanted, so a repaint runs as soon as it is asked for.
guint g_timeout_add_full(gint priority, guint interval, GSourceFunc function, gpointer data, GDestroyNotify notify) {
    const gint redraw = G_PRIORITY_HIGH_IDLE + 20; // GDK_PRIORITY_REDRAW
    GSource *source = g_timeout_source_new(priority == redraw ? 0 : interval);
    if (priority != G_PRIORITY_DEFAULT)
        g_source_set_priority(source, priority);
    g_source_set_callback(source, function, data, notify);
    guint id = g_source_attach(source, NULL);
    g_source_unref(source);
    return id;
}
