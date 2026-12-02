"""Explicit NFStream -> UNSW-NB15 feature mapping for LIVE mode.

RULES: only features listed in MAPPING are produced. UNSW-NB15 features that need Argus/Bro internals or
sliding-window connection counters (sttl, swin, tcprtt, ct_* ...) are NOT available from NFStream and are
never fabricated. A model trained with the "full" profile therefore cannot be used live (live mode refuses).

Status legend: exact = same definition; approx = same concept, definition/units may differ slightly from
Argus (validate before trusting live accuracy).
"""
from .features import NUMERIC_COMPAT, CATEGORICAL_COMPAT

PROTO_NAMES = {1: "icmp", 2: "igmp", 6: "tcp", 17: "udp", 41: "ipv6", 47: "gre", 50: "esp",
               58: "ipv6-icmp", 89: "ospf", 132: "sctp"}

MAPPING = {
    "dur": ("bidirectional_duration_ms / 1000", "seconds", "exact"),
    "proto": ("protocol (IP protocol number -> name)", "string", "exact"),
    "spkts": ("src2dst_packets", "packets", "exact"),
    "dpkts": ("dst2src_packets", "packets", "exact"),
    "sbytes": ("src2dst_bytes", "bytes (IP size)", "approx"),
    "dbytes": ("dst2src_bytes", "bytes (IP size)", "approx"),
    "rate": ("(spkts + dpkts - 1) / dur", "packets/s", "approx"),
    "sload": ("sbytes * 8 / dur", "bits/s", "approx"),
    "dload": ("dbytes * 8 / dur", "bits/s", "approx"),
    "sinpkt": ("src2dst_mean_piat_ms", "ms", "approx"),
    "dinpkt": ("dst2src_mean_piat_ms", "ms", "approx"),
    "smean": ("src2dst_mean_ps", "bytes", "approx"),
    "dmean": ("dst2src_mean_ps", "bytes", "approx"),
}
PRODUCIBLE = set(MAPPING)
assert set(NUMERIC_COMPAT + CATEGORICAL_COMPAT) == PRODUCIBLE


def missing_for_live(model_features) -> list[str]:
    return [f for f in model_features if f not in PRODUCIBLE]


def map_flow(f) -> dict:
    """f: an NFStream flow (NFlow) with statistical_analysis=True. Returns a normalized row dict."""
    dur = f.bidirectional_duration_ms / 1000.0
    spk, dpk = f.src2dst_packets, f.dst2src_packets
    sb, db = f.src2dst_bytes, f.dst2src_bytes
    has_dur = dur > 0
    return {
        "src_ip": f.src_ip, "dst_ip": f.dst_ip, "src_port": f.src_port, "dst_port": f.dst_port,
        "proto": PROTO_NAMES.get(f.protocol, str(f.protocol)),
        "dur": dur, "spkts": spk, "dpkts": dpk, "sbytes": sb, "dbytes": db,
        # Zero-duration flows: rate/load are undefined -> None (imputed by the pipeline, not invented here)
        "rate": (spk + dpk - 1) / dur if has_dur else None,
        "sload": sb * 8 / dur if has_dur else None,
        "dload": db * 8 / dur if has_dur else None,
        "sinpkt": f.src2dst_mean_piat_ms, "dinpkt": f.dst2src_mean_piat_ms,
        "smean": f.src2dst_mean_ps, "dmean": f.dst2src_mean_ps,
    }
