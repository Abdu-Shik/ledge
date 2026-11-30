#!/bin/sh
# Builds dev/vptr/vptr (needs gcc, wayland-scanner, libwayland-client). Output is git-ignored.
set -e
cd "$(dirname "$0")"
wayland-scanner client-header wlr-virtual-pointer-unstable-v1.xml vp.h
wayland-scanner private-code wlr-virtual-pointer-unstable-v1.xml vp.c
gcc -O1 -o vptr vptr.c vp.c -lwayland-client
