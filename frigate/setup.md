# Frigate DVR Setup

Frigate records the cameras 24/7 to a dedicated drive. Recording
only: no object detection, no MQTT, no snapshots.

Current state (December 2026): Frigate records the living room
camera continuously. The garage OG is offline in Frigate because a
firmware update (1.1.0.123) moved it to a protocol the wyze-bridge
does not speak; the plan is to replace the garage camera with a
native RTSP camera and point the `garage_cam` input at it.

## Design

- Frigate pinned to 0.18.4 or later, never an earlier release.
- Port 5000 stays inside the Docker network and is not published.
  Only the authenticated port 8971 is published.
- The garage stream comes from the wyze-bridge go2rtc RTSP server
  (`rtsp://192.168.1.100:8554/garage_cam`, placeholder address).
- The living room stream comes directly from the camera's native
  RTSP server (`rtsp://<user>:<pass>@192.168.1.102:554/live`), with
  the credentials read from `frigate/.env` (copy `.env.example`).
- Retention: continuous 7 days, motion 0 days, on a 500 GB drive
  mounted at `/mnt/frigate` on the host, bind-mounted into the
  container as `/media/frigate`. At roughly 40 GB/day for two
  cameras, 7 days uses about 280 GB.

## Setup

1. Partition and format the recording drive (ext4), mount it at
   `/mnt/frigate`, and add an `/etc/fstab` entry by UUID so it
   mounts at boot.
2. Copy this `frigate/` folder to the Linux host.
3. Copy `.env.example` to `.env` and fill in the living room
   camera's RTSP username and password.
4. Replace the placeholder addresses in `config/config.yml` with
   your real LAN addresses.
5. Start it:

```bash
cd ~/frigate
sudo docker compose up -d
sudo docker compose logs -f
```

6. Open the Frigate web UI at `http://<host-ip>:8971` and confirm
   the living room camera shows recent recording segments under
   Recordings. Check disk usage with `df -h /mnt/frigate`.

## Notes

- The Roku channel does not play recordings yet. Frigate can serve
  any time window as an HLS playlist
  (`/api/<camera>/start/<ts>/end/<ts>/index.m3u8`); a Recordings
  section in the channel is a planned build step.
- Adding object detection later needs a Coral USB accelerator or
  significant CPU. It is off by design for now.
