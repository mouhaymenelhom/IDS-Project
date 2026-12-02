"""Dataset replay: feeds UNSW-NB15 records progressively through the engine at a configurable speed."""
import asyncio
import time

import pandas as pd

from .engine import Engine
from .features import normalize_columns

TICK = 0.1


class ReplayManager:
    def __init__(self, engine: Engine, csv_path):
        self.engine, self.csv_path = engine, csv_path
        self.task: asyncio.Task | None = None
        self.speed = 50.0
        self.position = 0
        self.total = 0
        self.loop_forever = False

    @property
    def running(self) -> bool:
        return self.task is not None and not self.task.done()

    def _load(self) -> pd.DataFrame:
        return normalize_columns(pd.read_csv(self.csv_path, low_memory=False))

    async def start(self, speed: float, loop_forever: bool):
        self.speed = max(1.0, min(float(speed), 5000.0))
        self.loop_forever = loop_forever
        if self.running:  # already running: just update speed
            return
        if self.engine.mode != "idle":
            raise RuntimeError(f"Cannot start replay while mode is '{self.engine.mode}'")
        if not self.csv_path.exists():
            raise FileNotFoundError(f"Replay file not found: {self.csv_path}")
        df = await asyncio.to_thread(self._load)
        self.position, self.total = 0, len(df)
        await self.engine.set_mode("replay", self._detail())
        self.task = asyncio.create_task(self._run(df))

    def _detail(self) -> dict:
        return {"position": self.position, "total": self.total, "speed": self.speed, "loop": self.loop_forever}

    async def _run(self, df: pd.DataFrame):
        try:
            while True:
                while self.position < self.total:
                    t0 = time.perf_counter()
                    size = max(1, round(self.speed * TICK))
                    chunk = df.iloc[self.position:self.position + size]
                    await self.engine.process(chunk, "replay")
                    self.position += len(chunk)
                    self.engine.detail = self._detail()
                    await asyncio.sleep(max(0.0, len(chunk) / self.speed - (time.perf_counter() - t0)))
                if not self.loop_forever:
                    break
                self.position = 0
        except asyncio.CancelledError:
            raise
        except Exception as e:  # surface failures instead of dying silently
            await self.engine.hub.broadcast({"type": "error", "data": f"Replay stopped: {e}"})
        finally:
            await self.engine.set_mode("idle")

    async def stop(self):
        if self.running:
            self.task.cancel()
            try:
                await self.task
            except asyncio.CancelledError:
                pass
