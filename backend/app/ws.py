"""WebSocket hub: broadcasts alerts / status / stats-updated events to connected Flutter clients."""
import json
import time

from fastapi import WebSocket


class Hub:
    def __init__(self):
        self.clients: set[WebSocket] = set()
        self._last_stats = 0.0

    async def connect(self, ws: WebSocket):
        await ws.accept()
        self.clients.add(ws)

    def disconnect(self, ws: WebSocket):
        self.clients.discard(ws)

    async def broadcast(self, message: dict):
        if not self.clients:
            return
        text = json.dumps(message, default=str)
        for ws in list(self.clients):
            try:
                await ws.send_text(text)
            except Exception:
                self.clients.discard(ws)

    async def notify_stats(self, min_interval: float = 1.0):
        now = time.monotonic()
        if now - self._last_stats >= min_interval:
            self._last_stats = now
            await self.broadcast({"type": "stats_updated"})
