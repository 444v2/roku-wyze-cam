# wyze-bridge setup on the Linux host

Run these on the Linux host. All commands are copy-pasteable.

Your cameras: OG `Garage Cam` and v2 `Living Room / Front Door` (RTSP
firmware). The bridge used here is the IDisposable fork
(`idisposablegithub365/wyze-bridge`), because the original mrlt8 bridge
does not support the OG. The fork routes the OG through its gwell-proxy,
LAN-direct with the `GWELL_LAN_IPS` pin in the compose file, and the v2
over its native RTSP feed (its TUTK stream is dead, see section 6).
No Cam Plus needed.

Verified Nov 24, 2026: both HLS feeds live in go2rtc. Garage Cam is
192.168.1.101, Living Room v2 is 192.168.1.102. The garage handshake
takes about 76 seconds, then streams with zero retransmits.

## 1. Check for Docker

```bash
docker --version && docker compose version
```

If Docker is not installed:

```bash
sudo apt update
sudo apt install -y docker.io docker-compose-v2
sudo usermod -aG docker <your-username>
```

Log out and back in after the usermod line, then re-run the version check.

## 2. Get a Wyze API ID and Key

The bridge needs these in addition to your Wyze email and password.

1. Go to the Wyze Developer Console at developer-api-console.wyze.com and
   sign in with your Wyze account.
2. Create an API key. Save the API ID and the API Key somewhere safe.
3. If the console asks for an app name, anything works, for example
   "wyze-bridge".

If your Wyze account has 2FA enabled, you also need your TOTP secret for
the `WYZE_TOTP_KEY` line in the compose file.

## 3. Open the firewall for the bridge

The Linux host firewall is on, so allow the bridge WebUI and HLS ports from your
home network only:

```bash
sudo ufw allow from 192.168.1.0/24 to any port 5080 proto tcp
sudo ufw allow from 192.168.1.0/24 to any port 1984 proto tcp
sudo ufw status numbered
```

## 4. Start the bridge

```bash
mkdir -p ~/wyze-bridge
cd ~/wyze-bridge
```

Copy `docker-compose.yml` from this folder into `~/wyze-bridge`, then edit
the four values: `WYZE_EMAIL`, `WYZE_PASSWORD`, `WYZE_API_ID`,
`WYZE_API_KEY`. Do not share this file; it holds your Wyze password.
If the password contains a `$`, write it as `$$`: Compose treats a lone
`$` as variable interpolation and mangles the value, which shows up as a
code 1000 invalid credentials error in the log. After any edit to the
file, apply it with `docker compose up -d`; `docker compose restart`
does not pick up file changes.

```bash
docker compose up -d
docker logs -f wyze-bridge
```

Watch the log until both cameras report streams. Press Ctrl+C to stop
following the log (the container keeps running).

## 5. Verify the streams

Open `http://192.168.1.100:5080` in a browser. Each camera should show a
live preview. The green `streaming` badge means go2rtc accepted the
stream; the second badge is the honest one: `live` means video arrived
in the last 30 seconds.

Confirm the exact stream name for each camera from the WebUI (click a
camera to see its stream links). Names are normalized to lowercase with
underscores, so `Garage Cam` becomes `garage_cam`. The v2 name contains
a slash, so check what its slug became; if it looks mangled, rename the
camera in the Wyze app to `Front Door` (slug `front_door`) and restart
the bridge.

Test the HLS URLs directly (quote them because of the `?`):

```bash
curl -s "http://192.168.1.100:1984/api/stream.m3u8?src=garage_cam" | head -8
curl -s "http://192.168.1.100:1984/api/stream.m3u8?src=living_room_rtsp" | head -8
```

Do not test `living_room__front_door`: that is the bridge's dead TUTK
stream for the v2, and it returns an empty playlist. If the garage
playlist comes back empty (HTTP 200, 0 bytes, instantly), the gwell
proxy has lost its link; check `sudo docker logs --tail 50 wyze-bridge
| grep -i "gwell"` for `CTRL KCP dead link detected` and for whether it
says `using LAN direct`.

If the first try returns nothing, wait a few seconds and retry: go2rtc
only dials the camera when something first pulls the stream.

You should see an `#EXTM3U` playlist. If curl returns nothing, check the
spelling against the WebUI and the container log.

## 6. Point the Roku channel at the streams

Put each verified HLS URL into the channel's `config.json`, rebuild, and
sideload. See the main README.

## The v2 uses its native RTSP feed

The v2 cannot go through the bridge over TUTK: go2rtc's Wyze source
refuses non-DTLS cameras ("only DTLS cameras are supported"), and this
v2's RTSP firmware has DTLS off. So the v2 uses its native RTSP feed
instead: the RTSP firmware serves `rtsp://<camera-ip>:554/live`
straight from the camera (port 554, not 8554, which is go2rtc's own
RTSP server port). Add it to go2rtc as stream `living_room_rtsp` via
the runtime API, using the RTSP username and password set in the Wyze
app when RTSP was enabled:

```bash
curl -s -X PUT --url-query "name=living_room_rtsp" --url-query 'src=rtsp://USER:PASS@192.168.1.102:554/live' http://192.168.1.100:1984/api/streams
```

Do not put it in go2rtc.yaml by hand: the bridge rewrites that file on
every startup. API-added streams last until go2rtc restarts, so the
add has to be repeated after a container restart. Its HLS URL is
`http://192.168.1.100:1984/api/stream.m3u8?src=living_room_rtsp`.

## 7. Keep the garage pin from going stale

The `GWELL_LAN_IPS` line in the compose file pins the Garage Cam to
192.168.1.101. That address is not yet reserved in the router's DHCP,
so if the camera ever gets a different address the LAN-direct link
breaks and the proxy falls back to the relay that died after ~12
minutes. Reserve 192.168.1.101 for the Garage Cam the same way the Linux host
address 192.168.1.100 was reserved.

## 8. Future options

- Bridge 4.6.x (beta/edge) adds `GO2RTC_EXTRA_STREAMS`, which would
  make the `living_room_rtsp` stream survive restarts. Still on 4.5.0
  for now.
- The dead v2 tile in the bridge WebUI can be hidden with
  `FILTER_MACS: "XXXXXXXXXXXX"` and `FILTER_BLOCKS: "true"` in the
  compose file. It needs a restart, which also wipes the RTSP stream,
  so fold it into the next restart rather than doing it on its own.

## Security notes

- Do not port-forward ports 5080, 8554, 8889, or 1984 on your router.
  The bridge is LAN-only by design.
- Streams have no login by default. That matches how the Roku channel
  needs to reach them, and the firewall rules above limit access to your
  home network.
- The bridge still needs internet to talk to Wyze's servers for login
  and signaling, even though the video stays on your LAN.
