"""
Pure-Python streaming parser and extractor for decrypted Nintendo 3DS .cia files.

Supports:
  - CIA header parsing (64-byte aligned sections)
  - TMD parsing (RSA/ECDSA signature sizes, big-endian content chunk records)
  - Fallback NCCH scanning when TMD records are missing or malformed
  - NCCH header parsing & encryption detection (checks actual magic bytes + flags)
  - IVFC RomFS Level 3 parsing (iterative traversal, UTF-16LE names, path sanitization)
  - SMDH metadata & 48x48 RGB565 Morton-tiled icon extraction (via Pillow if available)
  - Streaming file extraction with constant memory usage for multi-GB movie CIAs
"""

from __future__ import annotations

import base64
import io
import os
import re
import struct
from dataclasses import dataclass, field
from pathlib import Path
from typing import Callable, Optional

CHUNK_SIZE = 4 * 1024 * 1024  # 4 MiB streaming buffer
MEDIA_UNIT = 0x200
INVALID_OFFSET = 0xFFFFFFFF

VIDEO_EXTENSIONS = {
    ".moflex",
    ".mods",
    ".mp4",
    ".m4v",
    ".avi",
    ".mov",
    ".mkv",
    ".webm",
    ".mpg",
    ".mpeg",
    ".wmv",
}

# Total signature block size (4-byte type + signature + padding) per 3dbrew TMD spec
TMD_SIG_SIZES = {
    0x00010000: 4 + 0x200 + 0x3C,  # RSA_4096 SHA1
    0x00010001: 4 + 0x100 + 0x3C,  # RSA_2048 SHA1
    0x00010002: 4 + 0x3C + 0x40,   # ECDSA SHA1
    0x00010003: 4 + 0x200 + 0x3C,  # RSA_4096 SHA256
    0x00010004: 4 + 0x100 + 0x3C,  # RSA_2048 SHA256
    0x00010005: 4 + 0x3C + 0x40,   # ECDSA SHA256
}


class CIAParseError(Exception):
    """Raised when a CIA file cannot be parsed."""


class CIAEncryptedError(CIAParseError):
    """Raised when a CIA file appears to be encrypted."""


@dataclass
class RomFSFile:
    content_index: int
    content_id: int
    ncch_offset: int
    romfs_data_offset: int  # Absolute offset within the .cia file
    size: int
    romfs_path: str         # Relative sanitized POSIX path inside RomFS
    name: str
    is_video: bool


@dataclass
class NCCHInfo:
    content_index: int
    content_id: int
    offset: int
    size: int
    product_code: str
    title_id: str
    no_crypto: bool
    has_romfs: bool
    romfs_encrypted: bool
    file_count: int = 0
    video_count: int = 0


@dataclass
class CIAInfo:
    path: str
    file_size: int
    title_id: str
    short_title: str = ""
    long_title: str = ""
    publisher: str = ""
    icon_png_base64: Optional[str] = None
    contents: list[NCCHInfo] = field(default_factory=list)
    files: list[RomFSFile] = field(default_factory=list)
    videos: list[RomFSFile] = field(default_factory=list)
    warnings: list[str] = field(default_factory=list)
    encrypted: bool = False


def align_up(value: int, alignment: int) -> int:
    remainder = value % alignment
    return value if remainder == 0 else value + (alignment - remainder)


def _sanitize_component(name: str) -> str:
    cleaned = name.replace("\x00", "").replace("\\", "_").replace("/", "_").strip()
    cleaned = re.sub(r'[:*?"<>|]+', "_", cleaned)
    if cleaned in ("", ".", ".."):
        return "_"
    return cleaned


def _decode_utf16_str(raw: bytes) -> str:
    return raw.decode("utf-16le", errors="ignore").split("\x00", 1)[0].strip()


def _morton_index(x: int, y: int) -> int:
    """Return pixel offset inside a 3DS 8x8 Morton/Z-order tile."""
    return (
        (x & 1)
        | ((y & 1) << 1)
        | ((x & 2) << 1)
        | ((y & 2) << 2)
        | ((x & 4) << 2)
        | ((y & 4) << 3)
    )


def _decode_smdh_icon_png(icon_data: bytes, width: int = 48, height: int = 48) -> Optional[str]:
    """Decode a 3DS RGB565 Morton-tiled SMDH icon to a base64 PNG string."""
    expected = width * height * 2
    if len(icon_data) < expected:
        return None
    try:
        from PIL import Image
    except ImportError:
        return None

    img = Image.new("RGB", (width, height))
    pixels = img.load()
    tiles_per_row = width // 8

    for ty in range(height // 8):
        for tx in range(tiles_per_row):
            tile_base = (ty * tiles_per_row + tx) * 64 * 2
            for py in range(8):
                for px in range(8):
                    idx = tile_base + _morton_index(px, py) * 2
                    val = struct.unpack_from("<H", icon_data, idx)[0]
                    r = ((val >> 11) & 0x1F) * 255 // 31
                    g = ((val >> 5) & 0x3F) * 255 // 63
                    b = (val & 0x1F) * 255 // 31
                    pixels[tx * 8 + px, ty * 8 + py] = (r, g, b)

    buf = io.BytesIO()
    img.save(buf, format="PNG")
    return base64.b64encode(buf.getvalue()).decode("ascii")


def _parse_smdh(smdh: bytes) -> tuple[str, str, str, Optional[str]]:
    if len(smdh) < 0x36C0 or smdh[0:4] != b"SMDH":
        return "", "", "", None

    # Prefer English (index 1), then fallback to Japanese (0) or any non-empty slot
    order = [1, 0] + [i for i in range(2, 16)]
    short_title = long_title = publisher = ""
    for lang_idx in order:
        base = 0x08 + lang_idx * 0x200
        st = _decode_utf16_str(smdh[base : base + 0x80])
        lt = _decode_utf16_str(smdh[base + 0x80 : base + 0x180])
        pub = _decode_utf16_str(smdh[base + 0x180 : base + 0x200])
        if st or lt:
            short_title = st or lt
            long_title = lt or st
            publisher = pub
            break

    # Large 48x48 icon sits at 0x24C0..0x36C0
    icon_b64 = _decode_smdh_icon_png(smdh[0x24C0:0x36C0], 48, 48)
    return short_title, long_title, publisher, icon_b64


def _parse_tmd_chunks(tmd_data: bytes) -> tuple[str, list[tuple[int, int, int, int]]]:
    """Return (title_id_hex, [(content_id, content_index, content_type, content_size), ...])."""
    if len(tmd_data) < 4:
        return "", []

    sig_type = struct.unpack_from(">I", tmd_data, 0)[0]
    sig_size = TMD_SIG_SIZES.get(sig_type)
    if sig_size is None:
        return "", []

    if len(tmd_data) < sig_size + 0xB04:
        return "", []

    title_id = tmd_data[sig_size + 0x4C : sig_size + 0x54].hex().upper()
    content_count = struct.unpack_from(">H", tmd_data, sig_size + 0x9E)[0]
    chunks_off = sig_size + 0xB04

    chunks: list[tuple[int, int, int, int]] = []
    for i in range(content_count):
        rec_off = chunks_off + i * 0x30
        if rec_off + 0x30 > len(tmd_data):
            break
        cid, cidx, ctype, csize = struct.unpack_from(">IHHQ", tmd_data, rec_off)
        chunks.append((cid, cidx, ctype, csize))

    return title_id, chunks


def _scan_ncch_partitions(
    f, content_off: int, content_end: int
) -> list[tuple[int, int, int, int, int]]:
    """Fallback scanner returning [(abs_offset, cid, cidx, ctype, size), ...]."""
    results: list[tuple[int, int, int, int, int]] = []
    pos = content_off
    idx = 0
    while pos + 0x200 <= content_end:
        f.seek(pos)
        hdr = f.read(0x200)
        if len(hdr) < 0x200 or hdr[0x100:0x104] != b"NCCH":
            break
        csize_mu = struct.unpack_from("<I", hdr, 0x104)[0]
        csize = csize_mu * MEDIA_UNIT
        if csize < 0x200 or pos + csize > content_end:
            break
        results.append((pos, idx, idx, 0, csize))
        pos = align_up(pos + csize, 64)
        idx += 1
    return results


def _find_romfs_level3(f, romfs_start: int, romfs_end: int) -> Optional[int]:
    """Return absolute offset of RomFS Level 3 header, or None if unreadable/encrypted."""
    if romfs_start + 0x60 > romfs_end:
        return None
    f.seek(romfs_start)
    ivfc = f.read(0x60)
    if len(ivfc) < 0x60:
        return None

    # Standard IVFC-wrapped RomFS
    if ivfc[0:4] == b"IVFC":
        master_hash_size = struct.unpack_from("<I", ivfc, 0x08)[0]
        lvl3_block_log2 = struct.unpack_from("<I", ivfc, 0x4C)[0]
        if 9 <= lvl3_block_log2 <= 16:
            block_size = 1 << lvl3_block_log2
        else:
            block_size = 0x1000

        candidates = [align_up(0x60 + master_hash_size, block_size)]
        if 0x1000 not in candidates:
            candidates.append(0x1000)

        for rel in candidates:
            abs_off = romfs_start + rel
            if abs_off + 0x28 <= romfs_end:
                f.seek(abs_off)
                hdr_len = struct.unpack("<I", f.read(4))[0]
                if hdr_len == 0x28:
                    return abs_off
        return None

    # Raw (unwrapped) Level 3 RomFS fallback
    if struct.unpack_from("<I", ivfc, 0)[0] == 0x28:
        return romfs_start

    return None


def _parse_romfs_files(
    f,
    lvl3_off: int,
    romfs_end: int,
    content_index: int,
    content_id: int,
    ncch_offset: int,
) -> list[RomFSFile]:
    if lvl3_off + 0x28 > romfs_end:
        return []

    f.seek(lvl3_off)
    hdr = f.read(0x28)
    (
        hdr_len,
        _dir_hash_off,
        _dir_hash_len,
        dir_meta_off,
        dir_meta_len,
        _file_hash_off,
        _file_hash_len,
        file_meta_off,
        file_meta_len,
        file_data_off,
    ) = struct.unpack("<10I", hdr)

    if hdr_len != 0x28:
        return []

    # Guard against corrupt tables consuming excessive RAM (cap at 64 MiB each)
    if dir_meta_len > 64 * 1024 * 1024 or file_meta_len > 64 * 1024 * 1024:
        raise CIAParseError("RomFS metadata table is unexpectedly large or corrupted.")
    if lvl3_off + dir_meta_off + dir_meta_len > romfs_end:
        raise CIAParseError("RomFS directory metadata extends past partition bounds.")
    if lvl3_off + file_meta_off + file_meta_len > romfs_end:
        raise CIAParseError("RomFS file metadata extends past partition bounds.")

    f.seek(lvl3_off + dir_meta_off)
    dir_table = f.read(dir_meta_len)
    f.seek(lvl3_off + file_meta_off)
    file_table = f.read(file_meta_len)

    abs_data_base = lvl3_off + file_data_off
    files: list[RomFSFile] = []

    if len(dir_table) < 0x18:
        return files

    # Iterative DFS over directory tree: stack entries are (dir_offset, parent_path_parts)
    stack: list[tuple[int, list[str]]] = [(0, [])]
    visited_dirs: set[int] = set()
    visited_files: set[int] = set()

    while stack:
        d_off, parent_parts = stack.pop()
        if d_off == INVALID_OFFSET or d_off in visited_dirs:
            continue
        if d_off + 0x18 > len(dir_table):
            continue
        visited_dirs.add(d_off)

        (
            _parent,
            next_sibling,
            first_child_dir,
            first_file,
            _next_hash,
            name_len,
        ) = struct.unpack_from("<6I", dir_table, d_off)

        name_raw = dir_table[d_off + 0x18 : d_off + 0x18 + name_len]
        dir_name = _decode_utf16_str(name_raw) if name_len else ""
        if d_off == 0 or not dir_name:
            current_parts = parent_parts
        else:
            current_parts = parent_parts + [_sanitize_component(dir_name)]

        # Push sibling directory first so children are processed first
        if next_sibling != INVALID_OFFSET and next_sibling not in visited_dirs:
            stack.append((next_sibling, parent_parts))

        # Walk files in this directory
        f_off = first_file
        while f_off != INVALID_OFFSET and f_off not in visited_files:
            if f_off + 0x20 > len(file_table):
                break
            visited_files.add(f_off)
            (
                _dir_parent,
                f_next_sibling,
                data_rel_off,
                data_len,
                _f_next_hash,
                f_name_len,
            ) = struct.unpack_from("<IIQQII", file_table, f_off)

            f_name_raw = file_table[f_off + 0x20 : f_off + 0x20 + f_name_len]
            f_name = _sanitize_component(_decode_utf16_str(f_name_raw) or f"file_{f_off:x}")
            rel_path = "/".join(current_parts + [f_name]) if current_parts else f_name
            ext = Path(f_name).suffix.lower()

            abs_file_off = abs_data_base + data_rel_off
            if data_len >= 0 and abs_file_off + data_len <= romfs_end:
                files.append(
                    RomFSFile(
                        content_index=content_index,
                        content_id=content_id,
                        ncch_offset=ncch_offset,
                        romfs_data_offset=abs_file_off,
                        size=data_len,
                        romfs_path=rel_path,
                        name=f_name,
                        is_video=ext in VIDEO_EXTENSIONS,
                    )
                )
            f_off = f_next_sibling

        # Push child directory
        if first_child_dir != INVALID_OFFSET and first_child_dir not in visited_dirs:
            stack.append((first_child_dir, current_parts))

    return files


def inspect_cia(cia_path: str | os.PathLike) -> CIAInfo:
    """Inspect a .cia file and list its metadata, contents, and embedded files."""
    path_str = str(Path(cia_path).expanduser().resolve())
    if not os.path.isfile(path_str):
        raise CIAParseError(f"File not found: {path_str}")

    file_size = os.path.getsize(path_str)
    if file_size < 0x2020:
        raise CIAParseError("File is too small to be a valid Nintendo 3DS .cia archive.")

    with open(path_str, "rb") as f:
        header = f.read(0x20)
        hdr_size, _cia_type, _cia_ver, cert_size, ticket_size, tmd_size, meta_size, content_size = (
            struct.unpack("<IHHIIIIQ", header)
        )

        if hdr_size != 0x2020:
            raise CIAParseError(
                f"Invalid CIA header size: 0x{hdr_size:X} (expected 0x2020). "
                "Is this a valid Nintendo 3DS .cia file?"
            )

        cert_off = align_up(hdr_size, 64)
        ticket_off = align_up(cert_off + cert_size, 64)
        tmd_off = align_up(ticket_off + ticket_size, 64)
        content_off = align_up(tmd_off + tmd_size, 64)
        content_end = min(content_off + content_size, file_size)
        meta_off = align_up(content_off + content_size, 64)

        if content_off >= file_size:
            raise CIAParseError("CIA content section offset lies beyond end of file.")

        info = CIAInfo(path=path_str, file_size=file_size, title_id="")

        # Parse TMD
        tmd_chunks: list[tuple[int, int, int, int]] = []
        if tmd_size > 0 and tmd_off + tmd_size <= file_size and tmd_size <= 16 * 1024 * 1024:
            f.seek(tmd_off)
            tmd_data = f.read(tmd_size)
            tid, tmd_chunks = _parse_tmd_chunks(tmd_data)
            info.title_id = tid

        # Parse optional Meta / SMDH
        if meta_size >= 0x3AC0 and meta_off + meta_size <= file_size:
            f.seek(meta_off + 0x400)
            smdh = f.read(0x36C0)
            st, lt, pub, icon_b64 = _parse_smdh(smdh)
            info.short_title = st
            info.long_title = lt
            info.publisher = pub
            info.icon_png_base64 = icon_b64

        # Build list of content partition spans: (abs_offset, cid, cidx, ctype, size)
        partitions: list[tuple[int, int, int, int, int]] = []
        if tmd_chunks:
            pos = content_off
            for cid, cidx, ctype, csize in tmd_chunks:
                if pos + csize <= file_size:
                    partitions.append((pos, cid, cidx, ctype, csize))
                pos = align_up(pos + csize, 64)
        else:
            info.warnings.append("TMD content records were unavailable; scanned NCCH partitions directly.")
            partitions = _scan_ncch_partitions(f, content_off, content_end)

        if not partitions:
            raise CIAParseError("No content partitions found inside the .cia archive.")

        saw_any_ncch = False
        saw_encrypted = False

        for abs_off, cid, cidx, ctype, csize in partitions:
            if abs_off + 0x200 > file_size:
                continue
            f.seek(abs_off)
            ncch_hdr = f.read(0x200)
            tmd_flag_encrypted = bool(ctype & 0x0001)

            if ncch_hdr[0x100:0x104] != b"NCCH":
                # Likely still encrypted at the CIA/TMD AES-CBC layer
                saw_encrypted = saw_encrypted or tmd_flag_encrypted or True
                continue

            saw_any_ncch = True
            ncch_tid = f"{struct.unpack_from('<Q', ncch_hdr, 0x108)[0]:016X}"
            if not info.title_id:
                info.title_id = ncch_tid
            product_code = ncch_hdr[0x150:0x160].rstrip(b"\x00").decode("ascii", errors="replace")
            ncch_flags = ncch_hdr[0x188:0x190]
            no_crypto = bool(ncch_flags[7] & 0x04)

            romfs_off_mu = struct.unpack_from("<I", ncch_hdr, 0x1B0)[0]
            romfs_size_mu = struct.unpack_from("<I", ncch_hdr, 0x1B4)[0]
            has_romfs = romfs_off_mu > 0 and romfs_size_mu > 0

            ncch_info = NCCHInfo(
                content_index=cidx,
                content_id=cid,
                offset=abs_off,
                size=csize,
                product_code=product_code,
                title_id=ncch_tid,
                no_crypto=no_crypto,
                has_romfs=has_romfs,
                romfs_encrypted=False,
            )

            if has_romfs:
                romfs_start = abs_off + romfs_off_mu * MEDIA_UNIT
                romfs_end = min(romfs_start + romfs_size_mu * MEDIA_UNIT, file_size)
                lvl3_off = _find_romfs_level3(f, romfs_start, romfs_end)
                if lvl3_off is None:
                    # Could be encrypted RomFS (trust actual bytes, not just flag)
                    ncch_info.romfs_encrypted = True
                    saw_encrypted = True
                else:
                    part_files = _parse_romfs_files(f, lvl3_off, romfs_end, cidx, cid, abs_off)
                    ncch_info.file_count = len(part_files)
                    ncch_info.video_count = sum(1 for item in part_files if item.is_video)
                    info.files.extend(part_files)
                    info.videos.extend(item for item in part_files if item.is_video)

            info.contents.append(ncch_info)

        if not saw_any_ncch and saw_encrypted:
            info.encrypted = True
            raise CIAEncryptedError(
                "This .cia file is encrypted (retail AES encryption). "
                "Decrypt it first (for example, on a 3DS with GodMode9: "
                "select the .cia → CIA image options → Decrypt file, "
                "or with batch-cia-3ds-decryptor), then import the decrypted .cia."
            )

        if not info.files and saw_encrypted:
            info.encrypted = True
            raise CIAEncryptedError(
                "The NCCH header was readable, but its RomFS partition is encrypted "
                "(no IVFC filesystem header found). Decrypt the .cia file first and try again."
            )

        # Sort videos largest-first so the main movie appears first
        info.videos.sort(key=lambda v: v.size, reverse=True)
        return info


def extract_romfs_file(
    cia_path: str | os.PathLike,
    entry: RomFSFile,
    dest_path: str | os.PathLike,
    progress_cb: Optional[Callable[[int, int], None]] = None,
) -> Path:
    """Stream a single RomFS file out of a .cia archive to disk."""
    dest = Path(dest_path)
    dest.parent.mkdir(parents=True, exist_ok=True)

    written = 0
    remaining = entry.size
    with open(cia_path, "rb") as src, open(dest, "wb") as dst:
        src.seek(entry.romfs_data_offset)
        while remaining > 0:
            to_read = min(CHUNK_SIZE, remaining)
            buf = src.read(to_read)
            if not buf:
                raise CIAParseError(
                    f"Unexpected end of .cia while extracting '{entry.romfs_path}' "
                    f"(got {written} of {entry.size} bytes)."
                )
            dst.write(buf)
            written += len(buf)
            remaining -= len(buf)
            if progress_cb:
                progress_cb(written, entry.size)

    return dest
