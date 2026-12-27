# CIA to MP4 Converter

A local macOS web app and CLI tool that imports **decrypted Nintendo 3DS `.cia` movie archives** (plus standalone `.moflex`, `.mods`, `.avi`, `.mkv`, `.mov`, or `.mp4` files), extracts the embedded video streams directly from RomFS, and converts them into broadly playable H.264/AAC `.mp4` files using FFmpeg.

## Requirements

- **Python 3** with `flask` (already installed) and optional `Pillow` (for decoding 3DS SMDH icons)
- **FFmpeg** with `ffprobe` (this Mac has FFmpeg 9.1 with native `moflex`, `mods`, `mobiclip`, `adpcm_ima_moflex`, and `fastaudio` decoding built in)

## Quick Start (Web App)

Double-click **`Launch_CIA_to_MP4.command`** in Finder, or run:

```bash
cd Apps/CIA-to-MP4
python3 app.py
```

Then open **http://127.0.0.1:5080** in your browser.

### Features
- **Drag & Drop upload** (streamed directly to disk for multi-GB movies)
- **Choose Local File (No Copy)…** (opens the native macOS Finder dialog and reads the `.cia` directly from disk with zero copying)
- **Direct local path input** (paste any path such as `~/Downloads/movie.cia`)
- **SMDH metadata & icon extraction** (displays the 3DS movie title, publisher, Title ID, and 48×48 icon when present)
- **Stereoscopic 3D controls**: Keep Original, 2D (Left Eye), 2D (Right Eye), or Side-by-Side 3D
- **Quality presets**: Balanced (CRF 20), High Quality (CRF 16), Compact (CRF 26), or Direct Copy
- **Live progress tracking** (both extraction and FFmpeg transcoding) with cancel support
- **Built-in video preview modal**, one-click **Download MP4**, and **Reveal in Finder**

Converted files are saved in `Apps/CIA-to-MP4/output/`.

## CLI Usage

```bash
# Inspect contents of a .cia movie archive
python3 cli.py inspect movie.cia --all-files

# Convert main movie inside a .cia to MP4
python3 cli.py convert movie.cia

# Choose output path, quality, and 2D/3D mode
python3 cli.py convert movie.cia -o ~/Movies/movie.mp4 --quality high --stereo 2d_left

# Convert all video files found inside the archive
python3 cli.py convert movie.cia --all -o ~/Movies/

# Convert a standalone .moflex file directly
python3 cli.py convert clip.moflex -o clip.mp4

# Extract raw video files without re-encoding
python3 cli.py extract movie.cia -o ./extracted
```

## Notes on Encrypted `.cia` Files

Retail Nintendo 3DS `.cia` dumps use AES encryption. This tool does **not** include or download Nintendo encryption keys. If you import an encrypted `.cia`, it will detect the encryption and notify you. Decrypt the file first (for example on a 3DS with **GodMode9**: select the `.cia` → *CIA image options* → *Decrypt file*, or with a desktop decryptor such as `batch-cia-3ds-decryptor`), then import the decrypted `.cia` (or extracted `.moflex`).

## Tests

```bash
python3 test_converter.py
```

The test suite generates spec-accurate synthetic `.cia` archives (valid CIA header, TMD, NCCH, IVFC RomFS, and SMDH metadata + 48×48 Morton-tiled icon) containing real FFmpeg-generated video streams, verifies encrypted `.cia` detection, tests extraction and 2D left-eye cropping, and checks both the CLI and Flask API end-to-end.
