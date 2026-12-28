#!/usr/bin/env python3
"""
CLI tool for inspecting Nintendo 3DS .cia movie archives and converting them to .mp4.

Examples:
  python3 cli.py inspect movie.cia
  python3 cli.py convert movie.cia
  python3 cli.py convert movie.cia -o ./out --quality high --stereo 2d_left
  python3 cli.py convert clip.moflex -o clip.mp4
"""

from __future__ import annotations

import argparse
import sys
import tempfile
from pathlib import Path

from cia_decrypt import detect_decryption_environment
from cia_parser import (
    CIAEncryptedError,
    CIAParseError,
    extract_romfs_file,
    inspect_cia,
)
from converter import (
    QUALITY_PRESETS,
    STEREO_MODES,
    ConversionError,
    convert_to_mp4,
    probe_media,
)


def fmt_bytes(num: int) -> str:
    value = float(num)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024.0 or unit == "TB":
            return f"{value:.1f} {unit}" if unit != "B" else f"{int(value)} B"
        value /= 1024.0
    return f"{value:.1f} TB"


def fmt_duration(seconds: float) -> str:
    if seconds <= 0:
        return "unknown"
    total = int(round(seconds))
    h, rem = divmod(total, 3600)
    m, s = divmod(rem, 60)
    if h:
        return f"{h}:{m:02d}:{s:02d}"
    return f"{m}:{s:02d}"


def cmd_keys(_args: argparse.Namespace) -> int:
    env = detect_decryption_environment()
    kr = env["keyring"]
    print(f"Local keys dir:  {env['keys_dir']}")
    print(f"aes_keys.txt:    {kr['source_path'] or 'Not found'}")
    if kr["loaded"]:
        print(f"  Generator:     {'yes' if kr['has_generator'] else 'MISSING'}")
        print(f"  KeyX slots:    {', '.join(kr['slots_key_x']) or 'none'}")
        print(f"  Common keys:   {', '.join(str(i) for i in kr['common_keys_available']) or 'none'}")
        print(f"  CIA decrypt:   {'ready' if kr['can_decrypt_cia'] else 'missing common key'}")
        print(f"  NCCH decrypt:  {'ready' if kr['can_decrypt_ncch'] else 'missing slot0x2CKeyX/generator'}")
    print(f"seeddb.bin:      {kr['seeddb_path'] or 'Not found'} ({kr['seed_count']} seeds)")
    print(f"ctrtool on PATH: {'yes' if env['ctrtool_installed'] else 'no'}")
    if env["emulators"]:
        print("Emulators found:")
        for emu in env["emulators"]:
            print(
                f"  - {emu['name']}: app={'yes' if emu['app_installed'] else 'no'}, "
                f"aes_keys={'yes' if emu['has_aes_keys'] else 'no'}, "
                f"seeddb={'yes' if emu['has_seeddb'] else 'no'}"
            )
    else:
        print("Emulators found: none (Azahar, Citra, Lime3DS)")
    return 0


def cmd_inspect(args: argparse.Namespace) -> int:
    src = Path(args.input).expanduser().resolve()
    if src.suffix.lower() == ".cia":
        info = inspect_cia(src, keys_path=args.keys, seeddb_path=args.seeddb)
        print(f"File:       {info.path}")
        print(f"Size:       {fmt_bytes(info.file_size)}")
        print(f"Title ID:   {info.title_id or 'unknown'}")
        if info.decrypted_on_the_fly:
            print(f"Crypto:     Decrypted on the fly ({info.key_source})")
        if info.short_title:
            print(f"Title:      {info.short_title}")
        if info.long_title and info.long_title != info.short_title:
            print(f"Full Title: {info.long_title}")
        if info.publisher:
            print(f"Publisher:  {info.publisher}")
        print(f"Contents:   {len(info.contents)} NCCH partition(s)")
        for w in info.warnings:
            print(f"Warning:    {w}")
        print()
        if info.videos:
            print(f"Video files found ({len(info.videos)}):")
            for i, v in enumerate(info.videos):
                print(f"  [{i}] {v.romfs_path}  ({fmt_bytes(v.size)})")
        else:
            print("No video files detected by extension.")
        if args.all_files and info.files:
            print(f"\nAll RomFS files ({len(info.files)}):")
            for f in info.files:
                tag = " [VIDEO]" if f.is_video else ""
                print(f"  - {f.romfs_path} ({fmt_bytes(f.size)}){tag}")
    else:
        media = probe_media(src)
        print(f"File:       {media.path}")
        print(f"Format:     {media.format_name}")
        print(f"Duration:   {fmt_duration(media.duration_seconds)}")
        print(f"Size:       {fmt_bytes(media.size_bytes)}")
        for v in media.video_streams:
            print(f"Video #{v.index}:   {v.codec_name} {v.width}x{v.height} @ {v.fps} fps")
        for a in media.audio_streams:
            print(f"Audio #{a.index}:   {a.codec_name} {a.sample_rate} Hz ({a.channels} ch) {a.language}")
        if media.has_dual_video:
            print("Note:       Dual video streams detected (likely stereoscopic 3D).")
        elif media.likely_stereo_sbs:
            print("Note:       Wide aspect ratio detected (likely side-by-side 3D).")
    return 0


def _make_progress_printer(label: str):
    last_pct = {"val": -1}

    def on_progress(pct: float, extra: str = ""):
        bucket = int(pct)
        if bucket != last_pct["val"] or pct >= 100.0:
            last_pct["val"] = bucket
            suffix = f"  {extra}" if extra else ""
            sys.stdout.write(f"\r{label}: {pct:5.1f}%{suffix}   ")
            sys.stdout.flush()

    return on_progress


def cmd_extract(args: argparse.Namespace) -> int:
    src = Path(args.input).expanduser().resolve()
    out_dir = Path(args.output or ".").expanduser().resolve()
    out_dir.mkdir(parents=True, exist_ok=True)

    info = inspect_cia(src, keys_path=args.keys, seeddb_path=args.seeddb)
    targets = info.videos if not args.all_files else info.files
    if not targets:
        print("No matching files found inside the .cia archive.", file=sys.stderr)
        return 1

    for entry in targets:
        dest = out_dir / entry.romfs_path
        printer = _make_progress_printer(f"Extracting {entry.name}")
        extract_romfs_file(src, entry, dest, progress_cb=lambda cur, tot: printer((cur / max(tot, 1)) * 100))
        print(f"\nSaved: {dest}")
    return 0


def cmd_convert(args: argparse.Namespace) -> int:
    src = Path(args.input).expanduser().resolve()
    out_arg = Path(args.output).expanduser().resolve() if args.output else src.parent

    if src.suffix.lower() != ".cia":
        if out_arg.suffix.lower() == ".mp4":
            dst = out_arg
        else:
            out_arg.mkdir(parents=True, exist_ok=True)
            dst = out_arg / f"{src.stem}.mp4"
        printer = _make_progress_printer(f"Converting {src.name}")
        convert_to_mp4(
            src,
            dst,
            quality=args.quality,
            stereo_mode=args.stereo,
            audio_stream_pos=args.audio_track,
            progress_cb=lambda st: printer(st["percent"], f"fps={st['fps']} speed={st['speed']}"),
        )
        print(f"\nDone: {dst}")
        return 0

    info = inspect_cia(src, keys_path=args.keys, seeddb_path=args.seeddb)
    if not info.videos:
        print("No video files found inside this .cia archive.", file=sys.stderr)
        if info.files:
            print("Files inside RomFS:", file=sys.stderr)
            for item in info.files[:20]:
                print(f"  - {item.romfs_path} ({fmt_bytes(item.size)})", file=sys.stderr)
        return 1

    if args.index is not None:
        if args.index < 0 or args.index >= len(info.videos):
            print(f"Invalid video index {args.index}. Valid range: 0..{len(info.videos)-1}", file=sys.stderr)
            return 1
        selected = [info.videos[args.index]]
    elif args.all:
        selected = info.videos
    else:
        selected = [info.videos[0]]

    multi = len(selected) > 1
    single_file_out = not multi and out_arg.suffix.lower() == ".mp4"
    if not single_file_out:
        out_arg.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="cia2mp4_") as tmp_dir:
        tmp_path = Path(tmp_dir)
        for i, entry in enumerate(selected):
            base_name = (
                info.short_title
                if (not multi and info.short_title and len(entry.name) <= 12)
                else Path(entry.name).stem
            )
            safe_stem = "".join(c if c.isalnum() or c in " -_." else "_" for c in base_name).strip(" ._") or src.stem
            dst = out_arg if single_file_out else out_arg / f"{safe_stem}.mp4"
            if dst.exists() and not args.overwrite:
                counter = 2
                while (dst.parent / f"{safe_stem}_{counter}.mp4").exists():
                    counter += 1
                dst = dst.parent / f"{safe_stem}_{counter}.mp4"

            extracted = tmp_path / f"{i}_{entry.name}"
            ext_printer = _make_progress_printer(f"[{i+1}/{len(selected)}] Extracting {entry.name}")
            extract_romfs_file(
                src,
                entry,
                extracted,
                progress_cb=lambda cur, tot: ext_printer((cur / max(tot, 1)) * 100),
            )
            print()

            conv_printer = _make_progress_printer(f"[{i+1}/{len(selected)}] Converting → {dst.name}")
            convert_to_mp4(
                extracted,
                dst,
                quality=args.quality,
                stereo_mode=args.stereo,
                audio_stream_pos=args.audio_track,
                progress_cb=lambda st: conv_printer(st["percent"], f"fps={st['fps']} speed={st['speed']}"),
            )
            print(f"\nSaved: {dst} ({fmt_bytes(dst.stat().st_size)})")

    return 0


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        prog="cia-to-mp4",
        description="Import decrypted Nintendo 3DS .cia movie files (or .moflex) and convert them to MP4.",
    )
    sub = parser.add_subparsers(dest="command", required=True)

    p_ins = sub.add_parser("inspect", help="Inspect a .cia or video file")
    p_ins.add_argument("input", help="Path to .cia, .moflex, or video file")
    p_ins.add_argument("--all-files", action="store_true", help="List every RomFS file inside the .cia")
    p_ins.add_argument("--keys", help="Path to user-supplied aes_keys.txt (Citra/Azahar format)")
    p_ins.add_argument("--seeddb", help="Path to optional seeddb.bin (for 9.6+ seed-crypto titles)")
    p_ins.set_defaults(func=cmd_inspect)

    p_ext = sub.add_parser("extract", help="Extract raw video files (or all RomFS files) from a .cia")
    p_ext.add_argument("input", help="Path to .cia file (auto-decrypts if aes_keys.txt is provided/found)")
    p_ext.add_argument("-o", "--output", help="Output directory (default: current directory)")
    p_ext.add_argument("--all-files", action="store_true", help="Extract all RomFS files, not just videos")
    p_ext.add_argument("--keys", help="Path to user-supplied aes_keys.txt (Citra/Azahar format)")
    p_ext.add_argument("--seeddb", help="Path to optional seeddb.bin (for 9.6+ seed-crypto titles)")
    p_ext.set_defaults(func=cmd_extract)

    p_conv = sub.add_parser("convert", help="Convert a .cia movie (or .moflex) to .mp4")
    p_conv.add_argument("input", help="Path to .cia or video file (auto-decrypts if aes_keys.txt is found)")
    p_conv.add_argument("-o", "--output", help="Output .mp4 path or directory")
    p_conv.add_argument("--keys", help="Path to user-supplied aes_keys.txt (Citra/Azahar format)")
    p_conv.add_argument("--seeddb", help="Path to optional seeddb.bin (for 9.6+ seed-crypto titles)")
    p_conv.add_argument(
        "--quality",
        choices=list(QUALITY_PRESETS.keys()),
        default="balanced",
        help="Encoding quality preset (default: balanced)",
    )
    p_conv.add_argument(
        "--stereo",
        choices=list(STEREO_MODES.keys()),
        default="auto",
        help="Stereoscopic 3D handling (default: auto)",
    )
    p_conv.add_argument("--audio-track", type=int, default=0, help="0-based audio stream index (default: 0)")
    p_conv.add_argument("--index", type=int, help="Convert only a specific video index from inspect")
    p_conv.add_argument("--all", action="store_true", help="Convert all video files found inside the .cia")
    p_conv.add_argument("--overwrite", action="store_true", help="Overwrite existing output MP4 if present")
    p_conv.set_defaults(func=cmd_convert)

    p_keys = sub.add_parser("keys", help="Check detected aes_keys.txt, seeddb.bin, and 3DS emulators")
    p_keys.set_defaults(func=cmd_keys)

    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    try:
        return args.func(args)
    except (CIAEncryptedError, CIAParseError, ConversionError) as exc:
        print(f"Error: {exc}", file=sys.stderr)
        return 1
    except KeyboardInterrupt:
        print("\nCancelled.", file=sys.stderr)
        return 130


if __name__ == "__main__":
    raise SystemExit(main())
