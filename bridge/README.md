# Pioneer development link

For single-player or a local Minecraft server. Use a dedicated CC:Tweaked turtle. No startup files are changed. The turtle opens an outbound WebSocket to 127.0.0.1 port 18473. On a remote server that address refers to the server machine.

1. In computercraft-server.toml, place this rule before the private-address deny rule. Keep the deny rule. Reload the world if necessary.

```toml
[[http.rules]]
host = "127.0.0.1"
port = 18473
action = "allow"
```

2. On the host with Node 20 or newer, install the ws dependency with `npm install --no-save ws@8` if needed. In this directory run `node server.cjs serve` or open start.cmd on Windows. Keep the directory private. Anyone with write access to .local-queue can issue controls.
3. In the turtle shell run `wget run https://raw.githubusercontent.com/rater193/cc-pioneer/main/bridge/link.lua`.
4. In a second host terminal in this folder run `node server.cjs pair 123456` using the displayed code within five minutes. Each launch needs a new pairing. Use `node server.cjs status` for inventory and fuel or `node server.cjs look` for adjacent blocks.
5. M on the turtle toggles movement. Available actions are forward, back, up, down, left and right. Left and right turn in place. Each run permits at most eight successful translations. No mining, placing, command execution or automatic return. Q disconnects. The turtle exits after ten minutes without a request. Use `node server.cjs stop` to close the host.

The bridge accepts one client and rejects browser origins. Use only on a trusted local machine. Remove the allow rule when done.
