"""
Optional on-the-fly streaming decryption for encrypted Nintendo 3DS .cia / NCCH files
using a USER-SUPPLIED `aes_keys.txt` (same format used by Citra, Azahar, and Lime3DS)
and optional `seeddb.bin` (for post-2015 9.6+ seed-crypto titles).

IMPORTANT: This module contains NO embedded or hardcoded Nintendo cryptographic keys.
It automatically discovers user-provided key files from:
  1. Explicit path (--keys / UI upload / CIA_AES_KEYS env var)
  2. Apps/CIA-to-MP4/keys/aes_keys.txt
  3. Local 3DS emulator sysdata folders (Azahar, Citra, Lime3DS)
"""

from __future__ import annotations

import hashlib
import os
import re
import shutil
import struct
from dataclasses import dataclass, field
from pathlib import Path
from typing import BinaryIO, Optional

from cryptography.hazmat.primitives.ciphers import Cipher, algorithms, modes

# Total signature block size (4-byte sig_type + signature + padding)
SIG_SIZES = {
    0x00010000: 4 + 0x200 + 0x3C,  # RSA_4096 SHA1
    0x00010001: 4 + 0x100 + 0x3C,  # RSA_2048 SHA1
    0x00010002: 4 + 0x3C + 0x40,   # ECDSA SHA1
    0x00010003: 4 + 0x200 + 0x3C,  # RSA_4096 SHA256
    0x00010004: 4 + 0x100 + 0x3C,  # RSA_2048 SHA256
    0x00010005: 4 + 0x3C + 0x40,   # ECDSA SHA256
}

APP_DIR = Path(__file__).resolve().parent
LOCAL_KEYS_DIR = APP_DIR / "keys"

KEY_SEARCH_PATHS = [
    LOCAL_KEYS_DIR / "aes_keys.txt",
    Path.home() / "Library/Application Support/Azahar/sysdata/aes_keys.txt",
    Path.home() / "Library/Application Support/Citra/sysdata/aes_keys.txt",
    Path.home() / "Library/Application Support/Lime3DS/sysdata/aes_keys.txt",
    Path.home() / ".local/share/azahar-emu/sysdata/aes_keys.txt",
    Path.home() / ".local/share/citra-emu/sysdata/aes_keys.txt",
    Path.home() / ".config/citra-emu/sysdata/aes_keys.txt",
]

SEEDDB_SEARCH_PATHS = [
    LOCAL_KEYS_DIR / "seeddb.bin",
    Path.home() / "Library/Application Support/Azahar/sysdata/seeddb.bin",
    Path.home() / "Library/Application Support/Citra/sysdata/seeddb.bin",
    Path.home() / "Library/Application Support/Lime3DS/sysdata/seeddb.bin",
    Path.home() / ".local/share/azahar-emu/sysdata/seeddb.bin",
    Path.home() / ".local/share/citra-emu/sysdata/seeddb.bin",
]

_MASK_128 = (1 << 128) - 1


def _rol128(value: int, bits: int) -> int:
    bits %= 128
    return ((value << bits) | (value >> (128 - bits))) & _MASK_128


def scramble_3ds_key(key_x: bytes, key_y: bytes, generator: bytes) -> bytes:
    """
    Standard 3DS AES hardware key scrambler:
      NormalKey = ROL128((ROL128(KeyX, 2) ^ KeyY) + Generator, 87)
    All inputs (including generator) come from the user's aes_keys.txt.
    """
    kx = int.from_bytes(key_x, "big")
    ky = int.from_bytes(key_y, "big")
    gen = int.from_bytes(generator, "big")
    mixed = (_rol128(kx, 2) ^ ky)
    normal = _rol128((mixed + gen) & _MASK_128, 87)
    return normal.to_bytes(16, "big")


@dataclass
class Keyring:
    source_path: Optional[str] = None
    generator: Optional[bytes] = None
    key_x: dict[int, bytes] = field(default_factory=dict)
    key_y: dict[int, bytes] = field(default_factory=dict)
    common_keys: dict[int, bytes] = field(default_factory=dict)      # Pre-scrambled common normal keys
    common_key_y: dict[int, bytes] = field(default_factory=dict)     # slot0x3DKeyY{idx}
    seeds: dict[int, bytes] = field(default_factory=dict)            # title_id_int -> 16-byte seed
    seeddb_path: Optional[str] = None

    @property
    def loaded(self) -> bool:
        return bool(self.source_path) and bool(self.key_x or self.common_keys or self.common_key_y)

    def get_common_key(self, index: int) -> Optional[bytes]:
        if index in self.common_keys:
            return self.common_keys[index]
        # Try deriving from slot0x3DKeyX + common_key_y[index] + generator
        if 0x3D in self.key_x and index in self.common_key_y and self.generator:
            return scramble_3ds_key(self.key_x[0x3D], self.common_key_y[index], self.generator)
        # Some aes_keys.txt files name slot0x3DKeyY directly as index 0
        if index == 0 and 0x3D in self.key_x and 0x3D in self.key_y and self.generator:
            return scramble_3ds_key(self.key_x[0x3D], self.key_y[0x3D], self.generator)
        return None

    def get_ncch_normal_key(
        self,
        slot: int,
        key_y: bytes,
        fixed_key: bool = False,
        seed_crypto: bool = False,
        program_id: int = 0,
    ) -> tuple[Optional[bytes], str]:
        """Return (16-byte normal key or None, human-readable error message)."""
        if fixed_key:
            # FixedCryptoKey uses all-zero key (non-system titles)
            return b"\x00" * 16, ""

        if seed_crypto:
            seed = self.seeds.get(program_id)
            if seed is None:
                return (
                    None,
                    f"This title uses 9.6+ seed crypto (Title ID {program_id:016X}), "
                    "and no matching seed was found. Add seeddb.bin (from your emulator's "
                    "sysdata/ folder or GodMode9) to keys/seeddb.bin.",
                )
            key_y = hashlib.sha256(key_y + seed).digest()[:16]

        kx = self.key_x.get(slot)
        if kx is None:
            return (
                None,
                f"Missing slot0x{slot:02X}KeyX in aes_keys.txt "
                f"({self.source_path or 'no key file loaded'}).",
            )
        if self.generator is None:
            return (
                None,
                f"Missing 'generator' constant in aes_keys.txt "
                f"({self.source_path or 'no key file loaded'}).",
            )
        return scramble_3ds_key(kx, key_y, self.generator), ""

    def summary(self) -> dict:
        return {
            "loaded": self.loaded,
            "source_path": self.source_path,
            "has_generator": self.generator is not None,
            "slots_key_x": [f"0x{s:02X}" for s in sorted(self.key_x)],
            "common_keys_available": sorted(
                set(self.common_keys) | set(self.common_key_y)
            ),
            "seed_count": len(self.seeds),
            "seeddb_path": self.seeddb_path,
            "can_decrypt_cia": bool(
                self.loaded
                and (self.common_keys or (0x3D in self.key_x and self.common_key_y and self.generator))
            ),
            "can_decrypt_ncch": bool(self.loaded and 0x2C in self.key_x and self.generator),
        }


def _parse_hex_key(raw: str) -> Optional[bytes]:
    cleaned = re.sub(r"[^0-9a-fA-F]", "", raw)
    if len(cleaned) != 32:
        return None
    return bytes.fromhex(cleaned)


def load_seeddb(seeddb_path: str | os.PathLike) -> dict[int, bytes]:
    """Parse a standard 3DS seeddb.bin into {title_id_int: 16-byte seed}."""
    path = Path(seeddb_path)
    if not path.is_file():
        return {}
    data = path.read_bytes()
    if len(data) < 16:
        return {}
    count = struct.unpack_from("<I", data, 0)[0]
    seeds: dict[int, bytes] = {}
    for i in range(count):
        off = 16 + i * 32
        if off + 24 > len(data):
            break
        tid = struct.unpack_from("<Q", data, off)[0]
        seed = data[off + 8 : off + 24]
        seeds[tid] = seed
    return seeds


def load_aes_keys(
    keys_path: Optional[str | os.PathLike] = None,
    seeddb_path: Optional[str | os.PathLike] = None,
) -> Keyring:
    """
    Parse a Citra/Azahar/Lime3DS format `aes_keys.txt` file and optional `seeddb.bin`.
    If no path is specified, checks CIA_AES_KEYS env var and standard local paths.
    """
    kr = Keyring()

    # Locate aes_keys.txt
    target_keys: Optional[Path] = None
    if keys_path:
        p = Path(keys_path).expanduser()
        if p.is_file():
            target_keys = p.resolve()
    else:
        env_path = os.environ.get("CIA_AES_KEYS", "").strip()
        if env_path and Path(env_path).expanduser().is_file():
            target_keys = Path(env_path).expanduser().resolve()
        else:
            for cand in KEY_SEARCH_PATHS:
                if cand.is_file():
                    target_keys = cand.resolve()
                    break

    if target_keys is not None:
        kr.source_path = str(target_keys)
        text = target_keys.read_text(encoding="utf-8", errors="ignore")
        for line in text.splitlines():
            line = line.split("#", 1)[0].split(";", 1)[0].strip()
            if "=" not in line:
                continue
            k, v = line.split("=", 1)
            key_name = k.strip().lower()
            val = _parse_hex_key(v.strip())
            if val is None:
                continue

            if key_name in ("generator", "scramblergen", "generatorconstant"):
                kr.generator = val
                continue

            m_common = re.fullmatch(r"(?:common|commonkey|commonnormal|common_key)(\d+)", key_name)
            if m_common:
                kr.common_keys[int(m_common.group(1))] = val
                continue

            m_cy = re.fullmatch(r"(?:slot0x3dkeyy|commonkeyy|common0x3dkeyy)(\d+)", key_name)
            if m_cy:
                kr.common_key_y[int(m_cy.group(1))] = val
                continue

            m_sx = re.fullmatch(r"slot0x([0-9a-f]{2})keyx", key_name)
            if m_sx:
                kr.key_x[int(m_sx.group(1), 16)] = val
                continue

            m_sy = re.fullmatch(r"slot0x([0-9a-f]{2})keyy", key_name)
            if m_sy:
                kr.key_y[int(m_sy.group(1), 16)] = val
                continue

    # Locate optional seeddb.bin
    target_seed: Optional[Path] = None
    if seeddb_path:
        p = Path(seeddb_path).expanduser()
        if p.is_file():
            target_seed = p.resolve()
    else:
        env_seed = os.environ.get("CIA_SEEDDB", "").strip()
        if env_seed and Path(env_seed).expanduser().is_file():
            target_seed = Path(env_seed).expanduser().resolve()
        else:
            candidates = list(SEEDDB_SEARCH_PATHS)
            if target_keys is not None:
                candidates.insert(0, target_keys.parent / "seeddb.bin")
            for cand in candidates:
                if cand.is_file():
                    target_seed = cand.resolve()
                    break

    if target_seed is not None:
        kr.seeddb_path = str(target_seed)
        kr.seeds = load_seeddb(target_seed)

    return kr


def detect_decryption_environment() -> dict:
    """Report detected local key files, emulators, and CLI tools."""
    kr = load_aes_keys()
    emulators = []
    for name, app_path, sysdata_path in [
        ("Azahar", Path("/Applications/Azahar.app"), Path.home() / "Library/Application Support/Azahar/sysdata"),
        ("Citra", Path("/Applications/Citra.app"), Path.home() / "Library/Application Support/Citra/sysdata"),
        ("Lime3DS", Path("/Applications/Lime3DS.app"), Path.home() / "Library/Application Support/Lime3DS/sysdata"),
    ]:
        if app_path.exists() or sysdata_path.exists():
            emulators.append(
                {
                    "name": name,
                    "app_installed": app_path.exists(),
                    "has_aes_keys": (sysdata_path / "aes_keys.txt").is_file(),
                    "has_seeddb": (sysdata_path / "seeddb.bin").is_file(),
                }
            )
    return {
        "keyring": kr.summary(),
        "ctrtool_installed": shutil.which("ctrtool") is not None,
        "emulators": emulators,
        "keys_dir": str(LOCAL_KEYS_DIR),
    }


def decrypt_ticket_title_key(ticket_data: bytes, keyring: Keyring) -> tuple[Optional[bytes], str]:
    """Decrypt the TitleKey inside a CIA Ticket using the user's common key."""
    if len(ticket_data) < 4:
        return None, "Ticket data is too small."
    sig_type = struct.unpack_from(">I", ticket_data, 0)[0]
    sig_size = SIG_SIZES.get(sig_type)
    if sig_size is None or len(ticket_data) < sig_size + 0xB2:
        return None, "Unsupported or truncated CIA ticket signature block."

    enc_title_key = ticket_data[sig_size + 0x7F : sig_size + 0x8F]
    title_id = ticket_data[sig_size + 0x9C : sig_size + 0xA4]
    common_key_idx = ticket_data[sig_size + 0xB1]

    common_key = keyring.get_common_key(common_key_idx)
    if common_key is None:
        return (
            None,
            f"Missing retail common key index {common_key_idx} in aes_keys.txt "
            "(need common0..5 or slot0x3DKeyX + slot0x3DKeyY0 + generator).",
        )

    iv = title_id + b"\x00" * 8
    decryptor = Cipher(algorithms.AES(common_key), modes.CBC(iv)).decryptor()
    return decryptor.update(enc_title_key) + decryptor.finalize(), ""


def _add_counter(base_ctr: bytes, block_delta: int) -> bytes:
    val = (int.from_bytes(base_ctr, "big") + block_delta) & _MASK_128
    return val.to_bytes(16, "big")


def ncch_romfs_initial_ctr(ncch_hdr: bytes, romfs_offset_bytes: int) -> bytes:
    """Compute the 16-byte big-endian AES-CTR initial counter for an NCCH RomFS region."""
    ncch_ver = struct.unpack_from("<H", ncch_hdr, 0x112)[0]
    partition_id_le = ncch_hdr[0x108:0x110]
    if ncch_ver == 1:
        # Version 1: little-endian partition ID + 4 zero bytes + big-endian byte offset
        return partition_id_le + b"\x00\x00\x00\x00" + struct.pack(">I", romfs_offset_bytes)
    # Version 0 or 2: reversed (big-endian) partition ID + type 0x03 (RomFS) + 7 zero bytes
    return partition_id_le[::-1] + b"\x03" + b"\x00" * 7


def ncch_secondary_key_slot(ncch_hdr: bytes) -> int:
    """Return the AES keyslot used for NCCH RomFS/ExeFS secondary crypto."""
    flag3 = ncch_hdr[0x18B]
    return {
        0x00: 0x2C,
        0x01: 0x25,  # 7.x crypto
        0x0A: 0x18,  # 9.3.x New3DS crypto
        0x0B: 0x1B,  # 9.6.x New3DS crypto
    }.get(flag3, 0x2C)


def decrypt_cbc_slice(
    raw_file: BinaryIO,
    part_start: int,
    rel_offset: int,
    length: int,
    title_key: bytes,
    content_index: int,
) -> bytes:
    """
    Random-access decrypt an arbitrary slice from an AES-128-CBC encrypted CIA content
    partition without decrypting preceding gigabytes.
    """
    if length <= 0:
        return b""

    start_block = rel_offset // 16
    start_pad = rel_offset % 16
    aligned_rel = start_block * 16
    aligned_len = ((start_pad + length + 15) // 16) * 16

    if start_block == 0:
        iv = struct.pack(">H", content_index) + b"\x00" * 14
    else:
        raw_file.seek(part_start + aligned_rel - 16)
        iv = raw_file.read(16)
        if len(iv) < 16:
            raise ValueError("Unexpected EOF reading CBC IV block.")

    raw_file.seek(part_start + aligned_rel)
    ciphertext = raw_file.read(aligned_len)
    if len(ciphertext) < aligned_len:
        # Handle non-block-aligned tail safely
        pad = (16 - (len(ciphertext) % 16)) % 16
        if pad:
            ciphertext += b"\x00" * pad

    decryptor = Cipher(algorithms.AES(title_key), modes.CBC(iv)).decryptor()
    plaintext = decryptor.update(ciphertext) + decryptor.finalize()
    return plaintext[start_pad : start_pad + length]


def decrypt_ctr_bytes(
    ciphertext: bytes,
    rel_offset: int,
    normal_key: bytes,
    initial_ctr: bytes,
) -> bytes:
    """Random-access decrypt bytes from an AES-128-CTR encrypted NCCH region."""
    if not ciphertext:
        return b""
    block_delta = rel_offset // 16
    byte_skip = rel_offset % 16
    ctr = _add_counter(initial_ctr, block_delta)
    decryptor = Cipher(algorithms.AES(normal_key), modes.CTR(ctr)).decryptor()
    if byte_skip:
        padded = decryptor.update((b"\x00" * byte_skip) + ciphertext) + decryptor.finalize()
        return padded[byte_skip:]
    return decryptor.update(ciphertext) + decryptor.finalize()


@dataclass
class PartitionCrypto:
    """Encryption descriptor attached to an NCCH content partition inside a .cia."""
    part_start: int
    content_index: int
    title_key: Optional[bytes] = None          # Non-None when CIA/TMD AES-CBC layer is active
    romfs_rel_start: int = 0                   # Offset of RomFS relative to part_start
    romfs_key: Optional[bytes] = None          # Non-None when NCCH RomFS AES-CTR layer is active
    romfs_ctr: Optional[bytes] = None

    def read_partition(self, raw_file: BinaryIO, rel_offset: int, length: int) -> bytes:
        if self.title_key is not None:
            return decrypt_cbc_slice(
                raw_file, self.part_start, rel_offset, length, self.title_key, self.content_index
            )
        raw_file.seek(self.part_start + rel_offset)
        return raw_file.read(length)

    def read_romfs(self, raw_file: BinaryIO, abs_cia_offset: int, length: int) -> bytes:
        rel_in_part = abs_cia_offset - self.part_start
        data = self.read_partition(raw_file, rel_in_part, length)
        if self.romfs_key is not None and self.romfs_ctr is not None:
            rel_in_romfs = rel_in_part - self.romfs_rel_start
            data = decrypt_ctr_bytes(data, rel_in_romfs, self.romfs_key, self.romfs_ctr)
        return data
