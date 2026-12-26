"""SSRF protection — fail-closed guard blocking private IPs, metadata endpoints, and disguised addresses."""

from __future__ import annotations

import ipaddress
import os
import socket
from typing import Optional
from urllib.parse import urlparse

_BLOCKED_HOSTS = frozenset(
    {
        "169.254.169.254",  # AWS / GCP / Azure metadata
        "metadata.google.internal",
        "metadata.google.com",
        "100.100.100.200",  # Alibaba Cloud metadata
    }
)

_BLOCKED_CIDRS = (
    ipaddress.ip_network("0.0.0.0/8"),
    ipaddress.ip_network("10.0.0.0/8"),
    ipaddress.ip_network("100.64.0.0/10"),  # CGNAT / Alibaba metadata range
    ipaddress.ip_network("127.0.0.0/8"),
    ipaddress.ip_network("169.254.0.0/16"),
    ipaddress.ip_network("172.16.0.0/12"),
    ipaddress.ip_network("192.0.0.0/24"),
    ipaddress.ip_network("192.168.0.0/16"),
    ipaddress.ip_network("198.18.0.0/15"),
    ipaddress.ip_network("224.0.0.0/4"),
    ipaddress.ip_network("240.0.0.0/4"),
    ipaddress.ip_network("255.255.255.255/32"),
    ipaddress.ip_network("::/128"),
    ipaddress.ip_network("::1/128"),
    ipaddress.ip_network("64:ff9b:1::/48"),
    ipaddress.ip_network("fc00::/7"),
    ipaddress.ip_network("fe80::/10"),
    ipaddress.ip_network("ff00::/8"),
)

_PUBLIC_PROTOCOL_IPS = frozenset(
    ipaddress.ip_address(ip) for ip in ("192.0.0.9", "192.0.0.10")
)


def _embedded_ipv4(addr: ipaddress.IPv6Address) -> ipaddress.IPv4Address | None:
    """Extract embedded IPv4 from mapped, compatible, NAT64, or 6to4 IPv6 addresses."""
    if addr.ipv4_mapped is not None:
        return addr.ipv4_mapped
    packed = addr.packed
    if packed[:12] == bytes.fromhex("0064ff9b0000000000000000"):
        return ipaddress.IPv4Address(packed[12:])
    if packed[:12] == bytes.fromhex("0000000000000000ffff0000"):
        return ipaddress.IPv4Address(packed[12:])
    if packed[:2] == b"\x20\x02":
        return ipaddress.IPv4Address(packed[2:6])
    if (
        packed[:12] == b"\x00" * 12
        and addr != ipaddress.IPv6Address("::")
        and addr != ipaddress.IPv6Address("::1")
    ):
        return ipaddress.IPv4Address(packed[12:])
    return None


def is_private_ip(ip_str: str) -> bool:
    """Return True if *ip_str* is private, loopback, link-local, or reserved."""
    try:
        addr = ipaddress.ip_address(ip_str.strip("[]"))
    except ValueError:
        return False
    if isinstance(addr, ipaddress.IPv6Address):
        embedded = _embedded_ipv4(addr)
        if embedded is not None:
            addr = embedded
    return addr not in _PUBLIC_PROTOCOL_IPS and any(
        addr in net for net in _BLOCKED_CIDRS
    )


def _disguised_ipv4(host: str) -> ipaddress.IPv4Address | None:
    """Decode decimal/hex/octal/short-dotted IPv4 literals via ``socket.inet_aton``."""
    try:
        packed = socket.inet_aton(host)
    except OSError:
        return None
    addr = ipaddress.IPv4Address(packed)
    if str(addr) == host:
        return None
    return addr


def check_ssrf(url: str) -> Optional[str]:
    """Validate *url* against SSRF risks. Returns an error string if blocked, else None."""
    if not url or not isinstance(url, str):
        return "Empty or invalid URL"

    parsed = urlparse(url.strip())
    if parsed.scheme and parsed.scheme.lower() not in ("http", "https"):
        return f"Blocked URL scheme: {parsed.scheme}"

    hostname = (parsed.hostname or "").strip().lower().rstrip(".")
    if not hostname:
        return "No hostname in URL"

    if hostname in _BLOCKED_HOSTS:
        return f"Blocked host: {hostname} (cloud metadata endpoint)"

    # IP literal check (IPv4 and IPv6 including ::ffff:...)
    try:
        literal = ipaddress.ip_address(hostname)
    except ValueError:
        literal = None

    if literal is not None:
        if isinstance(literal, ipaddress.IPv6Address):
            embedded = _embedded_ipv4(literal)
            if embedded is not None and str(embedded) in _BLOCKED_HOSTS:
                return f"Blocked host: {embedded} (cloud metadata endpoint)"
        if is_private_ip(hostname):
            return f"URL resolves to private IP: {hostname}"
        return None

    # Disguised IPv4 (decimal, hex, octal, short-dotted)
    disguised = _disguised_ipv4(hostname)
    if disguised is not None:
        disguised_str = str(disguised)
        if disguised_str in _BLOCKED_HOSTS:
            return f"Blocked host: {disguised_str} (cloud metadata endpoint)"
        if is_private_ip(disguised_str):
            return f"URL resolves to private IP: {disguised_str}"
        return None

    # DNS resolution check (fail-closed unless JARVIS_SSRF_FAIL_OPEN=1)
    try:
        resolved = socket.getaddrinfo(
            hostname,
            None,
            socket.AF_UNSPEC,
            socket.SOCK_STREAM,
        )
    except socket.gaierror:
        fail_open = os.environ.get("JARVIS_SSRF_FAIL_OPEN", "").strip().lower()
        if fail_open in ("1", "true", "yes"):
            return None
        return f"Could not resolve host (blocked, fail-closed): {hostname}"

    for _family, _stype, _proto, _canon, sockaddr in resolved:
        ip = sockaddr[0]
        if ip in _BLOCKED_HOSTS:
            return f"Blocked host: {ip} (cloud metadata endpoint)"
        if is_private_ip(ip):
            return f"URL resolves to private IP: {ip}"

    return None


__all__ = ["check_ssrf", "is_private_ip"]
