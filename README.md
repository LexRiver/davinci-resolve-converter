# DaVinci Resolve Converter for Linux

Linux video converter and proxy generator for DaVinci Resolve and DaVinci Resolve Studio. Fix missing AAC audio, reuse DJI LRF footage, and generate GPU-accelerated proxies from the command line, the optional GTK app or GNOME Files (Nautilus).

Use it with ordinary MP4 files from cameras, phones or screen recorders. DJI footage is optional. All processing runs locally with FFmpeg. You don't need to install anything inside Resolve.

## Which edition should I choose?

- **Studio** (default): if you can see the video but can't hear the audio, copy the original video without re-encoding and convert every audio track to 24-bit PCM in a QuickTime MOV. This is the fast path.
- **Free**: if Resolve on Linux can't decode the video either, transcode it to DNxHR and convert audio to 24-bit PCM. Proxies default to ProRes Proxy, not H.264. This takes longer and requires substantially more disk space.

[Blackmagic's Resolve 20 codec list](https://documents.blackmagicdesign.com/SupportNotes/DaVinci_Resolve_20_Supported_Codec_List.pdf) lists H.264 and H.265 decoding as Studio-only on Linux. A container change alone does not fix that limitation. The Free profile targets the listed Linux formats; compatibility can vary by Resolve version and hardware. **Try a short clip in your own installation before converting an entire shoot.**

## Installation

### Dependencies

The command-line tools work independently of Nautilus. On Ubuntu or Debian:

```sh
sudo apt update
sudo apt install ffmpeg python3 coreutils diffutils mawk
```

For the optional right-click menu and progress dialog:

```sh
sudo apt install nautilus zenity util-linux libnotify-bin
```

For the optional desktop app (Ubuntu 24.04 or newer, or equivalent GTK 4.12+ and Libadwaita 1.5+ packages for `/usr/bin/python3`):

```sh
sudo apt install python3-gi gir1.2-gtk-4.0 gir1.2-adw-1
```

On other Linux distributions, install the equivalent packages:

- Bash, GNU coreutils, `awk`, `cmp` and a recent FFmpeg with `ffprobe` and `-fps_mode` support. Look for encoders `dnxhd` (DNxHR), `prores_ks`, `libx264` and `aac` for the corresponding workflows. Distribution FFmpeg packages vary.
- Python 3 (standard library only) for the optional one-frame LRF alignment check. Without it, ambiguous clips fall back to the master.
- GNOME Files with Nautilus script support for right-click actions. Zenity and `setsid` provide progress and cancellation. `notify-send` is optional for MP4 export.
- A compatible VAAPI driver and FFmpeg build for GPU acceleration of eligible H.264 proxies. CPU encoding is available without a GPU.

### Download

```sh
git clone https://github.com/LexRiver/davinci-resolve-converter.git
cd davinci-resolve-converter
```

Or choose **Code → Download ZIP** on GitHub, extract the archive, open a terminal in the extracted folder, and use `bash install.sh` instead of `./install.sh` below.

### Install as your desktop user, without sudo

Choose **one** of these commands. Add `--dry-run` to preview the changes.

```sh
# CLI and Nautilus shortcuts
./install.sh --edition studio
./install.sh --edition free

# Both profiles, all codec choices, desktop app and Nautilus shortcuts
./install.sh --edition both --gui

# Desktop app and CLI without Nautilus
./install.sh --gui --no-nautilus --edition both

# CLI only, without touching Nautilus scripts
./install.sh --cli-only --edition free
```

The installer puts executables in `~/.local/bin/` and optional menu shortcuts in `~/.local/share/nautilus/scripts/`. Back up any customizations to matching files first. `--cli-only` skips menu installation and does not remove previously installed shortcuts.

On a fresh installation, `./install.sh` defaults to Studio. Explicit edition and codec preferences are saved in `~/.local/share/resolve-convert/defaults` for both CLI and menu actions. Selecting an edition resets unspecified codecs to `auto`. Running the installer without profile options keeps saved preferences.

**Both editions:** `--edition both` checks for the required FFmpeg encoders (`dnxhd`, `prores_ks`, `libx264`, `pcm_s24le`, `aac`). It doesn't download codecs or install Resolve. The regular menu and CLI default to Studio; additional **Free - …** shortcuts use Free defaults. You can also select `--edition free` or `--edition studio` per command, regardless of the installed profile. Both produce the same filenames; move previous outputs aside before switching methods on a clip. The older `deploy.sh` command still forwards to `install.sh`.

## Desktop app (optional)

After installing with `--gui`, open **Resolve Converter** from the desktop application menu or run `~/.local/bin/resolve-convert-gui`. You can also pass local video paths as arguments.

1. Drop files into the queue or choose files or a folder. Folder imports use the top level only. The queue shows video information and whether a matching LRF is present, not whether it is compatible.
2. Choose Studio or Free, the master codec, proxy mode, proxy codec, resolution and whether to allow hardware acceleration. MP4 files produce masters; MOV files always produce proxies only.
3. Click **Convert**. Watch the file count, step progress and estimated time. For DNxHR masters the app shows the estimated size and available space when known. **Cancel** stops this queue, preserving completed outputs.

The app runs the same CLI as the Nautilus actions. Its preferences are saved separately in `~/.config/resolve-convert/gui.json` (or under `XDG_CONFIG_HOME`). Reinstall with `--gui` to update the app. Omitting that flag leaves any previous installation in place.

## Command line

The examples use `resolve-convert` on your `PATH`. If the command isn't found, use `~/.local/bin/resolve-convert` instead. Quote paths containing spaces. Options go before `--`, followed by one or more input files.

```sh
# Convert MP4 to a master MOV using the installed defaults
resolve-convert -- 'Camera 01.MP4'

# Create a master and an automatic proxy for each recording
resolve-convert --auto-proxy -- DJI_001.MP4 DJI_002.MP4

# Override defaults for one run, ignoring any LRF
resolve-convert --edition free --codec dnxhr-sq --proxy-codec dnxhr-lb --master-proxy -- clip.mp4

# Generate a proxy for an existing MOV
resolve-convert --proxy-only -- edit.mov

# Export H.264/AAC for sharing, not as a Free editing master
resolve-export -- edit.mov

resolve-convert --show-settings
resolve-convert --help
```

Use `--proxy-height 720`, `540` or `360` to set the generated proxy size bound. At smaller sizes matching LRFs are encoded rather than copied. `--no-hardware` forces CPU encoding. Add `--progress` for a Zenity dialog, or `--progress-lines` for programmatic use (lines beginning with `# ` describe the stage, integer lines give percentages, diagnostics go to stderr). CLI overrides don't change your installation. `--show-settings` prints the selected edition, master codec preference and proxy codec preference, in that order.

### Choosing codecs

Use the same `--codec` and `--proxy-codec` options with `resolve-convert` for a single run or `./install.sh` to set defaults for the menu too. For example:

```sh
./install.sh --edition free --codec dnxhr-hqx --proxy-codec dnxhr-lb
```

**Master (`--codec`):**

- `auto`: copy in Studio. In Free, choose DNxHR HQ for common 8-bit input formats and HQX for higher or unrecognized bit depths.
- `copy`: preserve the video bitstream (Studio only).
- `dnxhr-sq`: 8-bit 4:2:2, smaller than HQ. A space-saving option for long recordings.
- `dnxhr-hq`: 8-bit 4:2:2, high quality.
- `dnxhr-hqx`: 10-bit 4:2:2, useful for 10-bit footage and color grading.

DNxHR is a lossy intermediate format. SQ and HQ reduce 10-bit sources to 8-bit. The FFmpeg encoder requires at least 256×120 and an even width. When the source frame count is available, the converter estimates master size using a synthetic DNxHR frame, PCM audio and a 1% margin. It checks free space before encoding. **The estimate excludes the proxy.** At 4K/25 fps, HQX video alone can take about 5.5 GB per minute.

**Proxy (`--proxy-codec`):**

- `auto`: Studio uses a matching camera preview directly or generates H.264. Free generates ProRes Proxy. `--proxy-only` defaults to ProRes Proxy in either edition.
- `prores`: Apple ProRes Proxy, an editing format with independently compressed frames.
- `dnxhr-lb`: DNxHR LB, an 8-bit low-bandwidth editing format.
- `h264`: compact H.264 (Studio only). An explicit codec forces encoding even when the camera video could otherwise be copied.

`--edition free` rejects `--codec copy` and `--proxy-codec h264`. Generated proxies fit within 1280×720 without upscaling. Encoding a proxy does not convert an existing MOV master into a Free-compatible format.

## Nautilus right-click menu

Select one or more local files in a writable folder, right-click and choose **Scripts**:

- **Convert MP4 to MOV** — create a master using your installed edition and codec.
- **Convert MP4 to MOV and generate Proxy** — also create a proxy, preferring a compatible DJI preview.
- **Convert MP4 to MOV and generate Proxy from Master** — ignore previews and retain all original frames. Use this for frame-accurate editing or slow motion.
- **Generate Proxy from MOV** — generate a proxy without converting the master again.
- **Convert MOV to MP4** — export H.264/AAC for sharing.

**With the GTK app** (`./install.sh --edition both --gui`), a video shortcut opens Resolve Converter and starts immediately. More right-click actions join the same window in submission order, one file at a time. This uses the desktop session D-Bus. Each job keeps its shortcut action and installed codec defaults, independent of the manual controls. **Convert** only processes manually added files; new shortcuts never start those files or replay completed jobs.

The progress bar follows the current file. MP4-to-MOV and proxy jobs also show estimated `HH:MM:SS` remaining **for the current step** when available. **Cancel** or closing the window stops the active job and cancels pending jobs. Unfinished temporary outputs are removed; originals and completed files are kept. The queue is not saved when the window closes.

**Without the GTK app**, MP4-to-MOV and proxy shortcuts use individual Zenity progress dialogs (Cancel or Escape stops that batch). MOV-to-MP4 uses optional desktop notifications. Without a graphical display the scripts run directly.

## Using the output in Resolve

```text
Footage/
├── DJI_001.MP4       original recording, kept
├── DJI_001.LRF       optional camera preview, kept
├── DJI_001.mov       master to import into Resolve
└── Proxy/
    └── DJI_001.mov   editing proxy
```

Import the **master MOV**, not the proxy. If needed, right-click the master in the Media Pool, select **Link Proxy Media**, choose the matching proxy, then use **Playback → Proxy Handling → Prefer Proxies**.

**Existing outputs are never overwritten.** To switch editions or codecs, move the previous master and proxy aside first. If only the proxy is missing, a combined action can verify and reuse the existing master. Check sync and picture quality before editing.

## How DJI LRF reuse works

The automatic action looks for the same basename with a `.LRF` extension (any capitalization). It checks timing, frame count, geometry and available timecode, not the camera model.

1. **Matching timing:** Studio with `auto` copies the camera video and converts the LRF's own audio to PCM. Free or an explicit proxy codec re-encodes the preview and uses the master audio instead.
2. **Half- or quarter-rate preview:** repeat frames to match the master and encode the chosen proxy format. Repeats don't recover missing motion.
3. **Missing or incompatible preview:** encode from the master. The dialog shows the fallback reason.

Re-encoded proxies from the combined actions copy all master PCM tracks unchanged.

<details>
<summary>Timing, alignment and hardware acceleration</summary>

Extra repeats at the end of constant-rate recordings are trimmed. For irregular timing, the converter tries to preserve gaps and compares presentation timestamps.

If doubling a constant-rate LRF leaves it one frame short, or gives an exact count but a small timecode mismatch, `resolve-lrf-alignment` compares grayscale samples near the start, middle and end. Only timecode differences of up to two frame numbers within the same second are considered. Two clear matches and no opposing vote are required. When the first LRF picture corresponds to the second master frame, the converter repeats the first picture and trims any surplus repeat at the end. Ambiguous footage falls back to the master.

Constant-rate 1280×720 LRF repeats targeting H.264 try VAAPI decoding and encoding (QP 16) if `/dev/dri/renderD128` is writable. On failure the CPU retries using `libx264`, `ultrafast`, CRF 18. Master-derived H.264 proxies use those CPU settings too. DNxHR and ProRes encoding run on the CPU.

</details>

## Verification and troubleshooting

The converter checks master format, dimensions, timing, frame count and audio metadata. Copied video is compared using SHA-256 packet samples at 16 positions, or 32 for sources over 1 GB, including the first and last packets. Intermediate seeks may repeat keyframes. Sampling can miss damage and does not check audio content.

Use `--full-verify` for full copied-video and decoded audio hashes. DNxHR video cannot match the original packet hashes, so this option instead decodes the transcoded master and compares decoded audio hashes. It cannot prove that two different video encodes depict the same scene. Generated proxies are checked for timing and audio layout.

- **Missing menu:** select a file, not empty space. Check `./install.sh --dry-run` and reopen Files. Non-Nautilus file managers can use the CLI.
- **No output:** check for existing files, disk space, write permissions and FFmpeg encoder support. Run the equivalent terminal command to see errors.
- **No dialog:** check `zenity`, `setsid` and the graphical desktop session.

## Updating and removing

Run `git pull --ff-only` in your clone or download the latest ZIP, then rerun `./install.sh` with your installation options. Retired shortcuts are archived under `~/.local/share/resolve-convert/retired/`; unrelated scripts are not removed.

To uninstall, preview the paths with `./install.sh --dry-run` using the same installation options. Remove only this project's files and any saved `~/.local/share/resolve-convert/defaults`. Do not remove shared directories or your media.

## Testing and reporting issues

`./smoke-test.sh` installs to a temporary home, generates synthetic footage and simulates the dialog. It requires Python 3 and ImageMagick in addition to the video tools, but not Resolve, private recordings, a GPU or a desktop session.

The optional GUI test requires GTK dependencies, `desktop-file-utils`, `dbus-daemon`, `xvfb` and `xauth`. Run `xvfb-run -a /usr/bin/python3 gui-smoke-test.py` to test a real conversion on an isolated display.

For bug reports, include your distribution, Resolve edition and version, FFmpeg version, selected codec, camera mode if relevant, and terminal errors. Remove private paths and identifying metadata before sharing logs.

## License

[MIT License](LICENSE) © 2026 [LexRiver](https://github.com/LexRiver). Independent project, not affiliated with Blackmagic Design or DJI.

## Optional bonus: JPEG resizing

Video installations don't require ImageMagick. To add **Resize JPG (Custom percent)** and **Resize JPG to half size**:

```sh
sudo apt install imagemagick zenity libnotify-bin
./install.sh --with-jpeg
```

You can combine options, for example `./install.sh --edition free --with-jpeg`. For command-line use, `resize-jpg 50 -- photo.jpg` creates `photo_50pct.jpg`. A normal video-only update leaves existing JPEG tools untouched.
