"""FastAPI application: REST + WebSocket for the NIDS dashboard."""
import asyncio
import json
import logging
from contextlib import asynccontextmanager

import pandas as pd
from fastapi import APIRouter, Depends, FastAPI, HTTPException, Query, WebSocket, WebSocketDisconnect
from fastapi.middleware.cors import CORSMiddleware

from . import config
from . import admin_auth
from .admin_routes import protected as admin_protected, router as admin_router
from .auth import auth_configured, init_firebase, require_user, ws_user
from .engine import Engine
from .es_store import EsStore
from .features import normalize_columns
from .geo import GeoIP
from .live import LiveMonitor
from .model_service import ModelService
from .replay import ReplayManager
from .schemas import LiveStart, PredictRequest, ReplayStart
from .ws import Hub

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(name)s: %(message)s")
log = logging.getLogger("nids")


class State:
    store: EsStore
    engine: Engine
    replay: ReplayManager
    live: LiveMonitor
    geo: GeoIP
    hub: Hub
    model: ModelService | None = None


S = State()


async def _flush_loop():
    while True:
        await asyncio.sleep(1.0)
        await S.store.flush_counts()


@asynccontextmanager
async def lifespan(app: FastAPI):
    if not init_firebase():
        log.warning("Firebase Admin SDK not configured - every API call returns 503 until FIREBASE_CREDENTIALS is set in .env")
    admin_auth.warn_if_default_credentials()
    S.hub = Hub()
    S.store = EsStore(config.ES_URL)
    await S.store.ensure_indices()
    S.geo = GeoIP(config.GEOIP_DB)
    try:
        S.model = ModelService(config.MODEL_PATH)
        log.info("Model loaded (%s profile, %d features, classes=%s)", S.model.profile,
                 len(S.model.features), S.model.classes)
    except Exception as e:
        S.model = None
        log.error("Model not loaded (%s). Run: python backend/train_model.py", e)
    S.engine = Engine(S.model, S.store, S.geo, S.hub)
    S.replay = ReplayManager(S.engine, config.REPLAY_CSV)
    S.live = LiveMonitor(S.engine)
    flusher = asyncio.create_task(_flush_loop())
    yield
    await S.replay.stop()
    await S.live.stop()
    flusher.cancel()
    await S.store.flush_counts()
    await S.store.close()


app = FastAPI(title="NIDS API", version="1.0.0", lifespan=lifespan)
app.add_middleware(CORSMiddleware, allow_origins=config.CORS_ORIGINS, allow_methods=["*"], allow_headers=["*"])

public = APIRouter(prefix="/api/v1")
api = APIRouter(prefix="/api/v1", dependencies=[Depends(require_user)])


# ---------------- public ----------------
@public.get("/health")
async def health():
    es_ok = await S.store.ping()
    if es_ok and not S.store.ready:
        await S.store.ensure_indices()
    return {
        "status": "ok" if (es_ok and S.model) else "degraded",
        "elasticsearch": es_ok, "model_loaded": S.model is not None,
        "model_profile": S.model.profile if S.model else None,
        "geoip_available": S.geo.available, "auth_configured": auth_configured(),
        "mode": S.engine.mode,
    }


# ---------------- protected ----------------
@api.post("/predict")
async def predict(req: PredictRequest):
    if S.model is None:
        raise HTTPException(503, "Model not loaded. Run backend/train_model.py first.")
    missing = [f for f in S.model.features if f not in req.features]
    if missing:
        raise HTTPException(422, f"Missing required features: {missing}")
    row = {**req.features, **(req.metadata.model_dump() if req.metadata else {})}
    df = normalize_columns(pd.DataFrame([row]))
    t0 = asyncio.get_running_loop().time()
    res = (await S.engine.process(df, "api", store_alerts=req.store))[0]
    res["latency_ms"] = round((asyncio.get_running_loop().time() - t0) * 1000, 2)
    return res


@api.get("/alerts")
async def alerts(
    q: str | None = None, attack_cat: str | None = None, severity: str | None = None,
    protocol: str | None = None, sort_by: str = "timestamp", order: str = "desc",
    page: int = Query(1, ge=1), size: int = Query(25, ge=1, le=200),
):
    return await _es(S.store.search_alerts(q, attack_cat, severity, protocol, sort_by, order, page, size))


@api.get("/stats")
async def stats():
    data = await _es(S.store.stats())
    data["mode"] = S.engine.status()
    return data


@api.get("/map-markers")
async def map_markers(limit: int = Query(500, ge=1, le=2000)):
    return {"geoip_available": S.geo.available, "markers": await _es(S.store.map_markers(limit))}


@api.get("/ml-metrics")
async def ml_metrics():
    if not config.METRICS_PATH.exists():
        raise HTTPException(404, "No evaluation results yet. Run backend/train_model.py")
    return json.loads(config.METRICS_PATH.read_text())


@api.get("/status")
async def status():
    return {**S.engine.status(), "live_support": S.live.support()}


@api.post("/control/replay/start")
async def replay_start(req: ReplayStart):
    if S.model is None:
        raise HTTPException(503, "Model not loaded")
    try:
        await S.replay.start(req.speed, req.loop)
    except FileNotFoundError as e:
        raise HTTPException(404, str(e))
    except RuntimeError as e:
        raise HTTPException(409, str(e))
    return S.engine.status()


@api.post("/control/replay/stop")
async def replay_stop():
    await S.replay.stop()
    return S.engine.status()


@api.post("/control/live/start")
async def live_start(req: LiveStart):
    if S.model is None:
        raise HTTPException(503, "Model not loaded")
    try:
        await S.live.start(req.interface)
    except RuntimeError as e:
        raise HTTPException(409, str(e))
    return S.engine.status()


@api.post("/control/live/stop")
async def live_stop():
    await S.live.stop()
    return S.engine.status()


async def _es(coro):
    try:
        return await coro
    except Exception as e:
        log.error("Elasticsearch error: %s", e)
        raise HTTPException(503, "Elasticsearch unavailable or index not ready")


app.include_router(public)
app.include_router(api)
app.include_router(admin_router)
app.include_router(admin_protected)


@app.websocket("/api/v1/ws/alerts")
async def ws_alerts(ws: WebSocket):
    if not await ws_user(ws):
        await ws.close(code=4401)
        return
    await S.hub.connect(ws)
    try:
        await ws.send_text(json.dumps({"type": "status", "data": S.engine.status()}))
        while True:
            await ws.receive_text()  # keep-alive; clients may send pings
    except WebSocketDisconnect:
        pass
    finally:
        S.hub.disconnect(ws)
