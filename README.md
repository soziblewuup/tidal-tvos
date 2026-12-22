# tidal-tvos

A clean, distraction-free Apple TV (tvOS) "Now Playing" display for a **Lyngdorf TDAI-1120** streaming amplifier (TIDAL Connect & other streaming sources).

## Features

- Full-screen blurred album artwork backdrop with atmospheric dark gradient
- Centered, cleanly framed high-resolution album cover (`1280x1280` from TIDAL)
- Track title, `Artist - Album`, TIDAL-style audio quality badge (`24-BIT 48kHz FLAC` in gold / `16-BIT 44.1kHz FLAC` in teal), and live Lyngdorf amplifier volume (`dB` / `MUTED`)
- Source badge (`TIDAL`) top-left and official `LYNGDORF` logo top-right
- Keeps Apple TV awake while music is playing; returns to a minimal idle screen and allows sleep when stopped
- Built-in OLED burn-in protection: slow, imperceptible whole-pixel orbital shift and softened luminance on static logos and text
- Hidden Settings screen (press **Select** on the Siri Remote) to change the Lyngdorf IP address anytime (defaults to `192.168.178.103`)

## How it works

Subscribes to the TDAI-1120's built-in StreamUnlimited event queue over the local network for instant track/artwork updates without rapid polling:

1. Initial snapshot: `GET http://<lyngdorf-ip>:8080/api/getData?path=player:player/data&roles=value`
2. Subscribe to `player:player/data`: `POST http://<lyngdorf-ip>:8080/api/event/modifyQueue`
3. Event long-poll (30s timeout, returns immediately on change): `GET http://<lyngdorf-ip>:8080/api/event/pollQueue?queueId=<id>&timeout=30`

## Building & Installing from Windows (No Mac required)

1. Push to `main` (or trigger **Build tvOS IPA** manually in the GitHub **Actions** tab).
2. Download the **`TidalTV-tvOS-ipa`** artifact from the completed workflow run and unzip it to get `TidalTV-tvOS.ipa`.
3. Install **iTunes** and **iCloud** (non-Microsoft Store installers) and **Sideloadly** on Windows.
4. Connect your Apple TV on the same Wi-Fi network (enable Developer Mode / Remote App pairing on Apple TV if prompted).
5. Drag `TidalTV-tvOS.ipa` into Sideloadly, enter your Apple ID, and click **Start** to sign and install it onto your Apple TV.
