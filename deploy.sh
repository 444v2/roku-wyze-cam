#!/bin/bash
# Build and sideload the Wyze Cams channel to a Roku on your LAN.
# Run from this folder: ./deploy.sh 192.168.1.XX <dev-mode-password>
# Only one sideloaded channel can exist per Roku. Re-run to update it.
set -e
ROKU_IP="$1"
PASSWORD="$2"
if [ -z "$ROKU_IP" ] || [ -z "$PASSWORD" ]; then
  echo "Usage: $0 <roku-ip> <dev-mode-password>"
  exit 1
fi
cd "$(dirname "$0")"
mkdir -p out
rm -f out/WyzeCams.zip
# manifest must sit at the archive root, with forward slashes.
zip -r out/WyzeCams.zip manifest config.json source components images
echo "Uploading out/WyzeCams.zip to http://$ROKU_IP ..."
curl -u "rokudev:$PASSWORD" -F "mysubmit=Install" -F "archive=@out/WyzeCams.zip" "http://$ROKU_IP/plugin_install"
echo "Done. The channel should launch on the Roku."
