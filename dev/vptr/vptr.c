// Fake pointer input for testing (wlr-virtual-pointer, Hyprland supports it): no input group needed.
// Build: dev/vptr/build.sh. Use: vptr move X Y W H (absolute, W×H = whole layout box) | vptr scroll N (+down)
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <wayland-client.h>
#include "vp.h"  // wayland-scanner client-header wlr-virtual-pointer-unstable-v1.xml vp.h
static struct zwlr_virtual_pointer_manager_v1 *mgr;
static void reg(void *d, struct wl_registry *r, uint32_t n, const char *i, uint32_t v) {
  if (!strcmp(i, zwlr_virtual_pointer_manager_v1_interface.name)) mgr = wl_registry_bind(r, n, &zwlr_virtual_pointer_manager_v1_interface, 2);
}
static void rem(void *d, struct wl_registry *r, uint32_t n) {}
static const struct wl_registry_listener rl = { reg, rem };
int main(int c, char **v) {
  struct wl_display *dpy = wl_display_connect(NULL); if (!dpy) return 1;
  struct wl_registry *r = wl_display_get_registry(dpy); wl_registry_add_listener(r, &rl, NULL); wl_display_roundtrip(dpy);
  if (!mgr) { fprintf(stderr, "no virtual pointer\n"); return 1; }
  struct zwlr_virtual_pointer_v1 *p = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(mgr, NULL);
  if (!strcmp(v[1], "move")) { zwlr_virtual_pointer_v1_motion_absolute(p, 0, atoi(v[2]), atoi(v[3]), atoi(v[4]), atoi(v[5])); zwlr_virtual_pointer_v1_frame(p); }
  else if (!strcmp(v[1], "scroll")) { int n = atoi(v[2]); for (int i = 0; i < abs(n); i++) {
      zwlr_virtual_pointer_v1_axis_source(p, 0);
      zwlr_virtual_pointer_v1_axis(p, 0, 0, wl_fixed_from_int(n > 0 ? 15 : -15));
      zwlr_virtual_pointer_v1_frame(p); wl_display_roundtrip(dpy); usleep(30000); } }
  wl_display_roundtrip(dpy); zwlr_virtual_pointer_v1_destroy(p); wl_display_roundtrip(dpy); return 0;
}
