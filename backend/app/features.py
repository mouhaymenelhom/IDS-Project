"""Feature schema shared by training, replay, the API and the live mapper.

UNSW-NB15 (train/test partition) columns: id, dur, proto, service, state, spkts, ... , attack_cat, label.
`label` (binary) and `attack_cat` are targets and `id` is an index: none of them may be used as features.

Two feature profiles are supported (chosen at training time, ONE model is served):
  * "compat": only features that a flow exporter (NFStream) can compute -> works for replay AND live.
  * "full":   all UNSW-NB15 features -> best offline accuracy, replay only (live mode is refused).
"""
import numpy as np
import pandas as pd

NORMAL = "Normal"
TARGET_CANDIDATES = ["attack_cat"]

CATEGORICAL_FULL = ["proto", "service", "state"]
NUMERIC_FULL = [
    "dur", "spkts", "dpkts", "sbytes", "dbytes", "rate", "sttl", "dttl", "sload", "dload", "sloss", "dloss",
    "sinpkt", "dinpkt", "sjit", "djit", "swin", "stcpb", "dtcpb", "dwin", "tcprtt", "synack", "ackdat",
    "smean", "dmean", "trans_depth", "response_body_len", "ct_srv_src", "ct_state_ttl", "ct_dst_ltm",
    "ct_src_dport_ltm", "ct_dst_sport_srv", "ct_dst_src_ltm", "is_ftp_login", "ct_ftp_cmd",
    "ct_flw_http_mthd", "ct_src_ltm", "ct_srv_dst", "is_sm_ips_ports",
]
CATEGORICAL_COMPAT = ["proto"]
NUMERIC_COMPAT = ["dur", "spkts", "dpkts", "sbytes", "dbytes", "rate", "sload", "dload",
                  "sinpkt", "dinpkt", "smean", "dmean"]

PROFILES = {
    "full": (NUMERIC_FULL, CATEGORICAL_FULL),
    "compat": (NUMERIC_COMPAT, CATEGORICAL_COMPAT),
}

# Column aliases (lower-cased) -> canonical name. Covers the raw UNSW-NB15 files and common variants.
ALIASES = {
    "sintpkt": "sinpkt", "dintpkt": "dinpkt", "smeansz": "smean", "dmeansz": "dmean",
    "res_bdy_len": "response_body_len", "ct_src_ ltm": "ct_src_ltm",
    "srcip": "src_ip", "dstip": "dst_ip", "sport": "src_port", "dsport": "dst_port",
    "source_ip": "src_ip", "destination_ip": "dst_ip",
}
META_COLUMNS = ["src_ip", "dst_ip", "src_port", "dst_port"]

_CANON_LABELS = {
    "normal": "Normal", "generic": "Generic", "exploits": "Exploits", "fuzzers": "Fuzzers", "dos": "DoS",
    "reconnaissance": "Reconnaissance", "analysis": "Analysis", "backdoor": "Backdoor",
    "backdoors": "Backdoor", "shellcode": "Shellcode", "worms": "Worms",
}


def normalize_columns(df: pd.DataFrame) -> pd.DataFrame:
    df = df.copy()
    df.columns = [ALIASES.get(str(c).strip().lower(), str(c).strip().lower()) for c in df.columns]
    return df


def clean_label(value) -> str:
    if value is None or (isinstance(value, float) and np.isnan(value)):
        return NORMAL
    s = str(value).strip()
    if s in ("", "-"):
        return NORMAL
    return _CANON_LABELS.get(s.lower(), s)


def prepare_features(df: pd.DataFrame, features, categorical) -> pd.DataFrame:
    """Coerce a normalized frame into the exact model input. Missing columns become NaN
    (the pipeline imputer, fitted on training data only, handles them)."""
    X = pd.DataFrame(index=df.index)
    for c in features:
        if c in categorical:
            if c in df:
                s = df[c].astype("string").str.strip().str.lower()
                X[c] = s.astype(object).where(s.notna(), np.nan)
            else:
                X[c] = np.nan
        else:
            if c in df:
                X[c] = pd.to_numeric(df[c], errors="coerce").replace([np.inf, -np.inf], np.nan)
            else:
                X[c] = np.nan
    return X
