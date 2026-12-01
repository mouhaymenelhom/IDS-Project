"""Elasticsearch access: alert index, per-bucket flow counters, dashboard aggregations."""
import ipaddress
import logging
import time

from elasticsearch import AsyncElasticsearch, helpers

from . import config

log = logging.getLogger("nids.es")

ALERTS_MAPPING = {
    "properties": {
        "timestamp": {"type": "date"},
        "src_ip": {"type": "ip"}, "dst_ip": {"type": "ip"},
        "src_port": {"type": "integer"}, "dst_port": {"type": "integer"},
        "protocol": {"type": "keyword"},
        "attack_cat": {"type": "keyword"},
        "confidence": {"type": "float"},
        "severity": {"type": "keyword"},
        "severity_rank": {"type": "integer"},
        "source": {"type": "keyword"},
        "true_category": {"type": "keyword"},
        "geo": {"properties": {
            "country": {"type": "keyword"}, "country_iso": {"type": "keyword"},
            "city": {"type": "keyword"}, "location": {"type": "geo_point"},
        }},
        "features": {"type": "object", "enabled": False},
    }
}
BUCKETS_MAPPING = {
    "properties": {
        "timestamp": {"type": "date"},
        "processed": {"type": "long"}, "malicious": {"type": "long"},
        "gt_malicious": {"type": "long"}, "gt_detected": {"type": "long"},
    }
}
SORTABLE = {"timestamp", "confidence", "severity_rank", "attack_cat", "src_ip", "dst_ip", "protocol"}
_SCRIPT = ("ctx._source.processed += params.p; ctx._source.malicious += params.m; "
           "ctx._source.gt_malicious += params.gm; ctx._source.gt_detected += params.gd;")


class EsStore:
    def __init__(self, url: str):
        self.es = AsyncElasticsearch(url, request_timeout=15)
        self.ready = False
        self._pending: dict[int, list[int]] = {}

    async def close(self):
        await self.es.close()

    async def ensure_indices(self) -> bool:
        try:
            for name, mapping in ((config.ALERTS_INDEX, ALERTS_MAPPING), (config.BUCKETS_INDEX, BUCKETS_MAPPING)):
                if not await self.es.indices.exists(index=name):
                    await self.es.indices.create(index=name, mappings=mapping)
            self.ready = True
        except Exception as e:
            log.error("Elasticsearch not ready: %s", e)
            self.ready = False
        return self.ready

    async def ping(self) -> bool:
        try:
            return bool(await self.es.ping())
        except Exception:
            return False

    # ---- writes ----
    async def index_alerts(self, alerts: list[dict]):
        if not alerts or not self.ready:
            return
        actions = []
        for a in alerts:
            doc = {k: v for k, v in a.items() if k != "id"}
            actions.append({"_index": config.ALERTS_INDEX, "_id": a["id"], "_source": doc})
        try:
            await helpers.async_bulk(self.es, actions, raise_on_error=False)
        except Exception as e:
            log.error("Bulk index failed: %s", e)

    def add_counts(self, processed: int, malicious: int, gt_malicious: int, gt_detected: int):
        bucket = int(time.time()) // config.BUCKET_SECONDS * config.BUCKET_SECONDS
        cur = self._pending.setdefault(bucket, [0, 0, 0, 0])
        for i, v in enumerate((processed, malicious, gt_malicious, gt_detected)):
            cur[i] += v

    async def flush_counts(self):
        if not self._pending or not self.ready:
            return
        pending, self._pending = self._pending, {}
        actions = []
        for bucket, (p, m, gm, gd) in pending.items():
            iso = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(bucket))
            actions.append({
                "_op_type": "update", "_index": config.BUCKETS_INDEX, "_id": str(bucket),
                "script": {"source": _SCRIPT, "params": {"p": p, "m": m, "gm": gm, "gd": gd}},
                "upsert": {"timestamp": iso, "processed": p, "malicious": m, "gt_malicious": gm, "gt_detected": gd},
            })
        try:
            await helpers.async_bulk(self.es, actions, raise_on_error=False)
        except Exception as e:
            log.error("Counter flush failed: %s", e)

    # ---- reads ----
    async def search_alerts(self, q, attack_cat, severity, protocol, sort_by, order, page, size) -> dict:
        filters = []
        if attack_cat:
            filters.append({"term": {"attack_cat": attack_cat}})
        if severity:
            filters.append({"term": {"severity": severity}})
        if protocol:
            filters.append({"term": {"protocol": protocol.lower()}})
        must = []
        if q:
            q = q.strip()
            should = []
            try:
                ipaddress.ip_address(q)
                should += [{"term": {"src_ip": q}}, {"term": {"dst_ip": q}}]
            except ValueError:
                pass
            esc = q.replace("\\", "\\\\").replace("*", "\\*").replace("?", "\\?")
            for f in ("attack_cat", "protocol", "severity", "geo.country", "geo.city"):
                should.append({"wildcard": {f: {"value": f"*{esc}*", "case_insensitive": True}}})
            must.append({"bool": {"should": should, "minimum_should_match": 1}})
        sort_by = sort_by if sort_by in SORTABLE else "timestamp"
        order = "asc" if order == "asc" else "desc"
        res = await self.es.search(
            index=config.ALERTS_INDEX,
            query={"bool": {"filter": filters, "must": must or [{"match_all": {}}]}},
            sort=[{sort_by: {"order": order, "unmapped_type": "keyword"}}],
            from_=max(0, (page - 1)) * size, size=size, track_total_hits=True,
        )
        return {
            "total": res["hits"]["total"]["value"], "page": page, "size": size,
            "items": [{"id": h["_id"], **h["_source"]} for h in res["hits"]["hits"]],
        }

    async def stats(self) -> dict:
        alerts = await self.es.search(
            index=config.ALERTS_INDEX, size=0, track_total_hits=True,
            aggs={"cats": {"terms": {"field": "attack_cat", "size": 30}},
                  "sev": {"terms": {"field": "severity", "size": 10}}},
        )
        buckets = await self.es.search(
            index=config.BUCKETS_INDEX, size=0,
            aggs={"p": {"sum": {"field": "processed"}}, "m": {"sum": {"field": "malicious"}},
                  "gm": {"sum": {"field": "gt_malicious"}}, "gd": {"sum": {"field": "gt_detected"}}},
        )
        recent = await self.es.search(
            index=config.BUCKETS_INDEX, size=120, sort=[{"timestamp": {"order": "desc"}}])
        a, b = alerts["aggregations"], buckets["aggregations"]
        processed, malicious = int(b["p"]["value"]), int(b["m"]["value"])
        gm, gd = int(b["gm"]["value"]), int(b["gd"]["value"])
        sev = {x["key"]: x["doc_count"] for x in a["sev"]["buckets"]}
        timeline = [{"t": h["_source"]["timestamp"], "processed": h["_source"]["processed"],
                     "malicious": h["_source"]["malicious"]} for h in reversed(recent["hits"]["hits"])]
        return {
            "total_processed": processed,
            "total_alerts": alerts["hits"]["total"]["value"],
            "normal": max(0, processed - malicious),
            "malicious": malicious,
            "critical_alerts": sev.get("critical", 0),
            # Detection rate = recall on flows whose ground-truth label is known (replay). None otherwise.
            "detection_rate": (gd / gm) if gm > 0 else None,
            "by_category": [{"key": x["key"], "count": x["doc_count"]} for x in a["cats"]["buckets"]],
            "by_severity": [{"key": k, "count": sev.get(k, 0)} for k in ("critical", "high", "medium", "low")],
            "timeline": timeline,
            "bucket_seconds": config.BUCKET_SECONDS,
        }

    async def map_markers(self, limit: int = 500) -> list[dict]:
        res = await self.es.search(
            index=config.ALERTS_INDEX, size=limit, sort=[{"timestamp": {"order": "desc"}}],
            query={"exists": {"field": "geo.location"}}, source_excludes=["features"],
        )
        return [{"id": h["_id"], **h["_source"]} for h in res["hits"]["hits"]]
