# Wyze Cams for Roku

A personal Roku channel that shows your Wyze cameras on the TV. There is no
official Wyze channel for Roku, so this uses a two-part setup:

```
Wyze cams -> wyze-bridge on your Linux host (Docker) -> HLS on your LAN -> this channel
```

- `wyze-bridge/` holds the bridge setup (runs on the Linux host).
- The rest of this folder is the Roku channel (BrightScript + SceneGraph).
- `frigate/` holds the optional DVR setup (Frigate NVR, recording only).

**Placeholder addresses:** every address in this repo is an example.
`192.168.1.100` is the Linux host running the bridge, `192.168.1.101`
is the garage camera, `192.168.1.102` is the living room camera.
Replace them with your real LAN addresses. Your real `config.json` is
gitignored; copy `config.example.json` to `config.json` and edit it.

**Current status (December 2026):** the living room v2 streams and
records fine. The garage OG stopped streaming through the bridge after
a firmware update (1.1.0.123) moved it to a protocol the bridge does
not speak; firmware rollback is not supported by Wyze, so the OG is
app-only for now and the plan is to replace the garage camera with a
native RTSP camera. Frigate records the living room camera
continuously to a 500 GB drive. The setup notes below describe the
system as verified on Nov 24, 2026, when both cameras streamed.

## Your cameras

- OG, `Garage Cam` - streams through the bridge's gwell-proxy, LAN-direct
  to the camera at 192.168.1.101 (pinned with `GWELL_LAN_IPS`, see
  `wyze-bridge/docker-compose.yml`). It used to go over Wyze's TCP relay
  and died after about 12 minutes; LAN-direct is the fix.
- v2, `Living Room / Front Door` - the bridge's TUTK stream is dead:
  go2rtc refuses it ("only DTLS cameras are supported") because the v2's
  RTSP firmware has DTLS off. It streams from its native RTSP feed
  instead, added to go2rtc as `living_room_rtsp`
  (`rtsp://<user>:<pass>@192.168.1.102:554/live`), and that is the slug in
  `config.json`, not `living_room__front_door`.

Verified working Nov 24, 2026: both HLS feeds live in go2rtc. The
garage handshake takes about 76 seconds, then streams with zero
retransmits. The living room tile in the bridge WebUI stays blank
because that tile is the dead TUTK stream; the working feed has no
tile there. The Roku channel does not use the WebUI tiles, it reads
the two working HLS URLs from `config.json`.

## Verified state, Nov 24, 2026

- Linux host: 192.168.1.100 (DHCP-reserved). Garage Cam: 192.168.1.101.
  Living Room v2: 192.168.1.102, MAC XX:XX:XX:XX:XX:XX.
- Garage Cam's 192.168.1.101 is pinned in the compose file but not yet
  reserved in the router's DHCP. Reserve it the same way the Linux host
  address was reserved, or the pin goes stale if the camera gets a
  different address.
- `living_room_rtsp` is added through the go2rtc API, so a bridge
  restart wipes it and it must be re-added (see `wyze-bridge/setup.md`).
  Bridge 4.6.x (beta/edge) adds `GO2RTC_EXTRA_STREAMS`, which would
  make it persistent; still on 4.5.0 for now.
- Optional cleanup: `FILTER_MACS: "XXXXXXXXXXXX"` with
  `FILTER_BLOCKS: "true"` hides the dead v2 tile from the WebUI.
  Fold it into the next restart, since a restart also wipes the RTSP
  stream.

## How it works

wyze-bridge logs in to your Wyze account, pulls each camera feed, and
re-serves it as a standard HLS stream at
`http://<xps-ip>:1984/api/stream.m3u8?src=<camera_name>`. Roku cannot play RTSP or Wyze's
native protocol, but its Video node plays HLS, so the channel just
plays those URLs.

Camera names are normalized to lowercase with underscores for spaces:
`Garage Cam` becomes `garage_cam`. The v2's bridge slug is
`living_room__front_door` (double underscore from the slash), but that
stream is dead, so `config.json` points the living room camera at
`living_room_rtsp`, the go2rtc-only RTSP stream.

Camera names and URLs live in `config.json`, so you can re-point the
channel without touching code.

## Part 1: wyze-bridge on the Linux host

See `wyze-bridge/setup.md` for the copy-paste steps. Short version:

1. Install Docker on the Linux host if it is not there yet.
2. Create a Wyze API ID and Key in the Wyze Developer Console
   (developer-api-console.wyze.com).
3. Open firewall ports 5080 and 1984 for your LAN.
4. Copy `wyze-bridge/docker-compose.yml` to the Linux host, fill in your Wyze
   email, password, API ID, and API Key.
5. `docker compose up -d`, then open `http://192.168.1.100:5080`. The
   Garage Cam should show a live preview. The Living Room tile stays
   blank, that is expected, its working feed is the go2rtc-only
   `living_room_rtsp` stream, checked at `http://192.168.1.100:1984`.
6. Note each camera's exact HLS URL from the bridge WebUI and put them in
   `config.json`. The working URLs are in the Verified state section
   above.

## Part 2: sideload the channel

1. Enable Developer Mode on the Roku: on the remote press Home x3, Up x2,
   Right, Left, Right, Left, Right. Enable the Development Application
   Installer, accept the agreement, set a password, let it reboot. Note
   the Roku IP (also under Settings, Network, About).
2. Build the install zip. From this folder on Windows:
   `.\deploy.ps1 -RokuIp <roku-ip> -Password <dev-mode-password>`
   (Or from Linux/macOS: `./deploy.sh <roku-ip> <dev-mode-password>`)
   This creates `out\WyzeCams.zip`. If the script's upload step fails
   with a 401, ignore it and install through the portal in the next step.
   The script's upload can fail with a 401 even when the password is
   right; the portal login with the same password works.
3. Install through the Roku web portal, the reliable method here:
   open `http://<roku-ip>/` in a browser, log in as `rokudev` with the
   dev password, browse to `out\WyzeCams.zip`, and click Install.
   The channel installs and launches. Repeat on each Roku with its own IP.
   Only one sideloaded channel can exist per Roku; reinstalling replaces
   it, so keep this as your sideloaded channel.

To build the zip by hand instead of the script: zip `manifest`,
`config.json`, `source`, `components`, and `images` (manifest at the
archive root), then upload the zip through the portal.

## Remote controls

- Grid (snapshots of both cameras, refreshed every 15 seconds by default):
  Left/Right or Up/Down picks a tile, OK opens it as live fullscreen
  video. Press * for settings, where Left/Right changes the refresh
  interval (5 to 60 seconds) and OK saves it.
- Fullscreen: Up/Down or Left/Right switches cameras, OK retries the
  stream, Back returns to the grid.

The grid uses snapshots, not live video, because the Roku has a single
hardware video decoder and can only play one live stream at a time.
Snapshots come from go2rtc (`/api/frame.jpeg?src=<stream>`); the
fullscreen view plays the HLS stream.

The screensaver only stays off while a Video node with
`disableScreenSaver` is playing, so the selected camera's stream
keeps playing in a tiny muted 2x2 tile in the corner while the grid
is showing. That holds off the screensaver and keeps the stream warm,
so fullscreen is instant.

## Troubleshooting

- Black screen or "Stream failed": open the HLS URL in a browser on the
  same network. If the browser cannot play it either, the bridge is the
  problem, not the channel. Check `docker logs wyze-bridge` on the Linux host.
- Channel shows "No cameras in config.json": the config file did not make
  it into the zip, or its JSON is invalid. Validate it, rebuild, reinstall.
- BrightScript logs: `telnet <roku-ip> 8085` while the channel runs.
- First load takes a few seconds: HLS live startup has a small buffer
  delay. That is normal; it is not a frozen stream.

## Files

- `manifest` - channel metadata
- `source/main.brs` - entry point
- `components/MainScene.xml` - list screen + fullscreen player layout
- `components/MainScene.brs` - list, playback, remote keys, retry
- `config.json` - your cameras (edit this after verifying slugs)
- `config.example.json` - format reference
- `deploy.ps1`, `deploy.sh` - build + sideload helpers
- `wyze-bridge/` - bridge docker-compose + setup guide
