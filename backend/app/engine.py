"""Detection engine: features -> model -> alerts -> Elasticsearch + WebSocket. Used by replay, live and /predict."""
import asyncio
import ipaddress
import time
import uuid
from datetime import datetime, timezone

import pandas as pd

from .es_store import EsStore
from .features import NORMAL, clean_label, prepare_features
from .geo import GeoIP
from .model_service import SEVERITY_RANK, ModelService, severity_for
from .ws import Hub

MAX_ALERT_BROADCAST_PER_BATCH = 20


def _ip(v) -> str | None:
    if v is None or (isinstance(v, float) and pd.isna(v)):
        return None
    try:
        return str(ipaddress.ip_address(str(v).strip()))
    except ValueError:
        return None


def _port(v) -> int | None:
    try:
        n = pd.to_numeric(v, errors="coerce")
        return None if pd.isna(n) or not (0 <= int(n) <= 65535) else int(n)
    except Exception:
        return None


def _col(df: pd.DataFrame, name: str) -> list:
    return df[name].tolist() if name in df.columns else [None] * len(df)


class Engine:
    def __init__(self, model: ModelService | None, store: EsStore, geo: GeoIP, hub: Hub):
        self.model, self.store, self.geo, self.hub = model, store, geo, hub
        self.mode = "idle"  # idle | replay | live
        self.detail: dict = {}

    async def set_mode(self, mode: str, detail: dict | None = None):
        self.mode, self.detail = mode, detail or {}
        await self.hub.broadcast({"type": "status", "data": self.status()})

    def status(self) -> dict:
        return {"mode": self.mode, "detail": self.detail}

    async def process(self, df: pd.DataFrame, source: str, store_alerts: bool = True) -> list[dict]:
        """df must have normalized column names. Returns one result dict per input row."""
        if self.model is None:
            raise RuntimeError("Model not loaded")
        X = prepare_features(df, self.model.features, self.model.categorical)
        cats, confs, _ = await asyncio.to_thread(self.model.predict, X)

        n = len(df)
        src_ip, dst_ip = [_ip(v) for v in _col(df, "src_ip")], [_ip(v) for v in _col(df, "dst_ip")]
        sport, dport = [_port(v) for v in _col(df, "src_port")], [_port(v) for v in _col(df, "dst_port")]
        proto = [None if v is None or pd.isna(v) else str(v).lower() for v in _col(df, "proto")]
        truth = [clean_label(v) for v in df["attack_cat"].tolist()] if "attack_cat" in df.columns else [None] * n
        feats = X.astype(object).where(X.notna(), None).to_dict("records")

        now = datetime.now(timezone.utc).isoformat()
        alerts, results = [], []
        malicious = gt_mal = gt_det = 0
        for i in range(n):
            cat, conf = str(cats[i]), float(confs[i])
            is_mal = cat != NORMAL
            res = {"attack_cat": cat, "confidence": conf, "is_malicious": is_mal, "alert_id": None}
            if truth[i] is not None and truth[i] != NORMAL:
                gt_mal += 1
                gt_det += int(is_mal)
            if is_mal:
                malicious += 1
                sev = severity_for(cat, conf)
                alert = {
                    "id": uuid.uuid4().hex, "timestamp": now,
                    "src_ip": src_ip[i], "dst_ip": dst_ip[i], "src_port": sport[i], "dst_port": dport[i],
                    "protocol": proto[i], "attack_cat": cat, "confidence": round(conf, 4),
                    "severity": sev, "severity_rank": SEVERITY_RANK[sev], "source": source,
                    "true_category": truth[i], "features": feats[i],
                }
                geo = self.geo.lookup(src_ip[i])
                if geo:
                    alert["geo"] = geo
                alerts.append(alert)
                res["alert_id"] = alert["id"]
                res["severity"] = sev
            results.append(res)

        self.store.add_counts(n, malicious, gt_mal, gt_det)
        if store_alerts and alerts:
            await self.store.index_alerts(alerts)
            for a in alerts[:MAX_ALERT_BROADCAST_PER_BATCH]:
                await self.hub.broadcast({"type": "alert", "data": a})
        await self.hub.notify_stats()
        return results
