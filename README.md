# myde

A Quickshell desktop shell for Hyprland: three black notches (workspaces in the
top-left corner, a clock island in the center, status in the top-right corner)
with hover popups and hidden edge drawers.

Design canvas: https://claude.ai/artifact/9CtF28gk5mV5gmZfsherRh
UX checklist: [docs/de-checklist.md](docs/de-checklist.md)

## Develop in a nested Hyprland

```sh
dev/run-nested.sh          # opens a Hyprland window running this shell
```

Inside the nested session the modifier is **ALT** (the host keeps SUPER):

| Keys        | Action                 |
|-------------|------------------------|
| ALT+Return  | foot terminal          |
| ALT+Q       | close window           |
| ALT+1..5    | switch workspace       |
| ALT+R       | restart the shell      |

QML reloads automatically on save. Logs: run `qs log -p shell.qml` from a
terminal inside the nested session.

### Fake monitor hotplug

From the host session, while the nested one is running:

```sh
dev/hotplug.sh add TEST-1      # plug in
dev/hotplug.sh remove TEST-1   # unplug
dev/hotplug.sh list
```

Not testable nested: real DPMS, brightness, lid switch, suspend, the GPU/HDMI path.
