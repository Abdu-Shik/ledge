#!/bin/sh
# ExecStopPost of ledge.service: end the shell's own background helpers after a crash. The unit
# uses KillMode=process so that apps opened from ledge survive, which spares these too; a leftover
# hyprsunset would keep night light on.
# Only orphans count (parent = the systemd user manager, which also runs this script), so the same
# commands running in a terminal opened from ledge are left alone.
cg=$(sed -n 's/^0:://p' /proc/self/cgroup)
# Read the list in one go: it changes as processes end, and a line-by-line read skips entries.
for pid in $(cat "/sys/fs/cgroup$cg/cgroup.procs"); do
    [ "$(ps -o ppid= -p "$pid" | tr -d ' ')" = "$PPID" ] || continue
    case "$(ps -o args= -p "$pid")" in
        *wf-recorder\ *) kill -INT "$pid" ;; # INT finishes the video file
        *hyprsunset\ -t\ *|*"pactl subscribe"|*"cava -p "*ledge-cava.conf|\
        *"gsettings monitor org.gnome.desktop.interface enable-animations"|\
        *"dbus-monitor --system type='signal',interface='org.freedesktop.login1."*) kill "$pid" ;;
    esac
done
exit 0
