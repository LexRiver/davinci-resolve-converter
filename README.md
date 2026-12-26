# DaVinci Resolve Converter for Linux

**Fix missing MP4 audio and generate editing proxies from the right-click menu in GNOME Files (Nautilus).** Built for DaVinci Resolve Studio on Ubuntu, with shortcuts for DJI cameras and a command-line interface for other Linux desktops.

If a clip plays in Resolve but its AAC audio is missing, this tool uses FFmpeg to **copy the video without re-encoding** and convert every audio track to **24-bit PCM** in a QuickTime MOV. It can also create a smaller working copy for editing, called a proxy.

You don't need a DJI camera. Any compatible MP4 can be converted, and proxies can be generated from the original video. If your camera records a separate low-resolution `.LRF` file, the tool can often reuse it instead of decoding 4K footage.

> [!IMPORTANT]
> The master MOV retains the original video codec. If your version of Resolve cannot decode that video, changing the audio and container won't fix it. Test one short clip before converting a whole shoot.

## Compatibility

- **Desktop:** The shortcuts target GNOME Files (Nautilus) on Ubuntu. They should also work on other Linux distributions with Nautilus script support and the dependencies below. Other file managers can use the [command-line tools](#command-line).
- **Cameras:** No camera-specific software is required. DJI `.LRF` reuse is optional. Other cameras can use the MP4 workflow without a sidecar.
- **Resolve Free on Linux:** This is not a general Free-edition transcoder. [Blackmagic's Resolve 20 codec list](https://documents.blackmagicdesign.com/SupportNotes/DaVinci_Resolve_20_Supported_Codec_List.pdf) lists H.264 and H.265 decoding as Studio-only on Linux. Copying these streams to MOV does not make them readable in Free. The combined proxy actions also use H.264 or the camera codec. For Free, use a supported master format such as DNxHR with PCM audio. **Generate Proxy from MOV** can create a ProRes proxy for an already compatible MOV. Check the codec list for your installed version.

## Quick start on Ubuntu

### 1. Install dependencies

```sh
sudo apt update
sudo apt install ffmpeg zenity python3 util-linux
```

Optional: install ImageMagick for JPEG resizing and `libnotify-bin` for desktop notifications from JPEG resizing and MP4 export:

```sh
sudo apt install imagemagick libnotify-bin
```

The right-click menu requires **GNOME Files (Nautilus)**. On other distributions, install the equivalent packages plus Bash, GNU coreutils, `awk` and `cmp`. Use a recent FFmpeg build with `ffprobe`, `-fps_mode`, `libx264`, AAC and `prores_ks`. The optional Python 3 alignment helper uses only the standard library. GPU acceleration is optional.

### 2. Download and install the scripts

On GitHub, choose **Code → Download ZIP**, extract it, then open a terminal in the folder containing `deploy.sh`. Alternatively, if you have Git installed:

```sh
git clone https://github.com/LexRiver/davinci-resolve-converter.git
cd davinci-resolve-converter
```

Run these commands **as your desktop user, without `sudo`**:

```sh
bash deploy.sh --dry-run
bash deploy.sh
```

The first command previews the paths. The second installs **video actions only** by default. To include the optional JPEG actions, run this instead:

```sh
bash deploy.sh --with-jpeg
```

The installer places the helpers in `~/.local/bin/` and the menu shortcuts in `~/.local/share/nautilus/scripts/`. It replaces matching files, so back up local customizations first. It does not install anything inside Resolve.

### 3. Convert your first clip

1. In Files, select one or more local MP4 files in a writable folder.
2. Right-click → **Scripts → Convert MP4 to MOV and generate Proxy**. If you only need audio, choose **Convert MP4 to MOV** instead.
3. Import the new **master MOV** into Resolve, not the file under `Proxy/`.
4. If Resolve doesn't link the proxy automatically, right-click the master in the Media Pool, choose **Link Proxy Media**, and select the corresponding proxy. Choose **Playback → Proxy Handling → Prefer Proxies** to edit with it.

For example, starting with `DJI_001.MP4` and an optional `DJI_001.LRF`:

```text
Footage/
├── DJI_001.MP4       original recording, kept
├── DJI_001.LRF       optional camera preview, kept
├── DJI_001.mov       master to import into Resolve
└── Proxy/
    └── DJI_001.mov   editing proxy
```

**Original media is never deleted. Existing outputs are not overwritten.** Allow space for both the master and the proxy. PCM audio can be much larger than AAC.

## Choosing a menu action

- **Convert MP4 to MOV** — copy the first video stream and convert all audio tracks to PCM.
- **Convert MP4 to MOV and generate Proxy** — prefer compatible DJI LRF footage, otherwise encode from the master.
- **Convert MP4 to MOV and generate Proxy from Master** — ignore the LRF and retain every original frame in a proxy up to 1280×720. Choose this for frame-accurate edits or slow motion.
- **Generate Proxy from MOV** — generate a ProRes Proxy from an existing MOV. ProRes is designed for editing and can take substantially more space than an H.264 proxy.
- **Convert MOV to MP4** — export H.264 video with AAC audio for sharing.

The optional JPEG actions (`--with-jpeg`) resize images to half size or a custom percentage, creating files such as `photo_50pct.jpg`.

### Progress and cancellation

MP4-to-MOV and proxy actions show a Zenity dialog with the file number, current step, progress and estimated `HH:MM:SS` remaining **for that step**. The estimate uses FFmpeg's processing speed and is hidden during verification.

**Cancel**, Escape or closing the window stops the current operation and the rest of the batch. Unfinished temporary outputs are removed, but completed files are kept. If a master was already completed, rerun the combined action to verify and reuse it. Without Zenity or a graphical display, the scripts run without the dialog.

## How DJI LRF reuse works

The automatic action looks for a sibling with the same basename and an `.LRF` extension in any capitalization. It checks timing, frame counts, geometry and available timecode rather than assuming a particular camera model or FPS cutoff.

1. **Matching frame rate and timing:** copy the LRF video without quality loss and convert its own audio tracks to 24-bit PCM. Verify the result against the LRF and compare its timing and audio layout with the master.
2. **Compatible half- or quarter-rate LRF:** repeat frames to match the master timeline and encode H.264. Repeating frames does not recover the missing motion. Use the **from Master** action when individual frames matter.
3. **Missing, incompatible or unverifiable LRF:** generate H.264 from the master. The progress dialog shows the fallback reason.

Both H.264 paths copy all PCM tracks from the master without re-encoding audio. Both use the same proxy filename. To switch methods, move the existing proxy aside first.

<details>
<summary>Timing, alignment and hardware acceleration</summary>

For constant-rate footage, extra repeats at the end are trimmed (for example, 422 frames doubled to 843 rather than 844). For irregular timing the converter checks presentation timestamps and tries to preserve gaps.

If doubling a constant-rate LRF leaves it one frame short, `resolve-lrf-alignment` compares grayscale samples near the start, middle and end. In this specific case it allows timecode labels differing by up to two frame numbers within the same second. Two clear, consistent matches and no opposing match are required before repeating a frame at the start or end. Ambiguous footage or a missing Python helper falls back to the master.

Generated H.264 proxies are capped at 1280×720 without upscaling, with a maximum keyframe interval of 30 frames. Constant-rate 1280×720 LRF repeats try VAAPI decoding and encoding (QP 16) if `/dev/dri/renderD128` is writable. If this fails, the CPU retries from the LRF using `libx264`, `ultrafast`, CRF 18. Master encodes use those CPU settings too.

</details>

## Command line

Nautilus isn't required for the command-line tools. The examples below are alternatives; run the one that matches your workflow. Quote paths containing spaces.

```sh
# Master only, or master plus an automatic proxy
~/.local/bin/resolve-convert -- 'Camera 01.MP4'
~/.local/bin/resolve-convert --progress --auto-proxy -- DJI_001.MP4 DJI_002.MP4

# Ignore camera previews, or create a ProRes proxy from an existing MOV
~/.local/bin/resolve-convert --master-proxy -- clip.mp4
~/.local/bin/resolve-convert --proxy-only -- edit.mov

# Export for sharing
~/.local/bin/resolve-export -- edit.mov

# Show all conversion options
~/.local/bin/resolve-convert --help
```

### Verification

The default checks compare video codec, dimensions, frame count, rate and duration, plus each audio track's PCM format, channel count, sample rate and duration. For copied video, SHA-256 hashes are compared at 16 positions, or 32 if the source exceeds 1 GB (1,000,000,000 bytes). The first and last packets are included; intermediate seeks may land on the same keyframe in short clips.

Sampling can miss damage between checks and audio changes that leave metadata intact. For a full comparison of copied video and decoded audio, including when reusing an existing master to create a missing proxy, use:

```sh
~/.local/bin/resolve-convert --full-verify --auto-proxy -- DJI_001.MP4
```

Full hashing is never automatic. Re-encoded video cannot match the original packet hashes; generated proxies are checked for timing and audio layout instead. Check sync in Resolve before editing.

## Troubleshooting

- **No Scripts menu:** select a local file rather than empty space. Check that you are using Nautilus and that `bash deploy.sh --dry-run` lists the expected scripts directory. Reopen Files if necessary.
- **Nothing was generated:** look for an existing output with the same name and check free space and write permissions. Run the equivalent command in a terminal to see FFmpeg errors.
- **The proxy was generated from the master:** check the LRF basename and timecode. Not every recording mode produces an interchangeable preview. The master fallback is intentional when sync is uncertain.
- **No progress window:** check that `zenity` and `setsid` are installed and run from a graphical desktop.

## Updating and removing the scripts

To update, download the new release or run `git pull --ff-only` in your clone, then rerun `bash deploy.sh` (or `bash deploy.sh --with-jpeg` to update the JPEG tools too). A video-only update leaves existing JPEG tools untouched. The installer archives the two retired deletion actions and the old LRF-only action under `~/.local/share/resolve-convert/retired/`. It leaves unrelated scripts alone.

To uninstall, run `bash deploy.sh --dry-run` (add `--with-jpeg` if applicable) to list the paths and remove only the installed files belonging to this project. Do not remove the shared `~/.local/bin` or Nautilus scripts directories. Generated media is independent of the installation.

## Testing and reporting issues

```sh
./smoke-test.sh
```

The test installs into a temporary home, generates synthetic clips and images, and simulates the dialog. It requires Python 3 and ImageMagick in addition to the video tools. It does not require Resolve, DJI hardware, a GPU or private footage.

When reporting a problem, include your distribution, FFmpeg version, camera model and recording mode if applicable, chosen action and terminal error. Remove private paths and identifying metadata before sharing logs. Please don't include personal footage in a pull request.

## License

[MIT License](LICENSE) © 2026 [LexRiver](https://github.com/LexRiver).

This is an independent project, not affiliated with Blackmagic Design or DJI.
