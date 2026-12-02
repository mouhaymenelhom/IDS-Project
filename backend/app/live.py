"""Live capture using NFStream (open-source flow exporter), mapped via live_mapper. Optional dependency."""
import asyncio
import logging
import threading

import pandas as pd

from .engine import Engine
from .live_mapper import PRODUCIBLE, map_flow, missing_for_live

log = logging.getLogger("nids.live")


def nfstream_installed() -> bool:
    try:
        import nfstream  # noqa: F401
        return True
    except Exception:
        return False


class LiveMonitor:
    def __init__(self, engine: Engine):
        self.engine = engine
        self.thread: threading.Thread | None = None
        self.stop_event = threading.Event()
        self.consumer: asyncio.Task | None = None
        self.queue: asyncio.Queue | None = None
        self.interface: str | None = None

    @property
    def running(self) -> bool:
        return self.consumer is not None and not self.consumer.done()

    def support(self) -> dict:
        model = self.engine.model
        missing = missing_for_live(model.features) if model else ["<model not loaded>"]
        return {"nfstream_installed": nfstream_installed(), "model_compatible": not missing,
                "missing_features": missing, "producible_features": sorted(PRODUCIBLE)}

    async def start(self, interface: str):
        sup = self.support()
        if not sup["nfstream_installed"]:
            raise RuntimeError("NFStream is not installed (pip install -r backend/requirements-live.txt, needs Npcap/libpcap)")
        if not sup["model_compatible"]:
            raise RuntimeError("Loaded model needs features live capture cannot compute: "
                               f"{sup['missing_features']}. Retrain with --profile compat.")
        if self.engine.mode != "idle":
            raise RuntimeError(f"Cannot start live capture while mode is '{self.engine.mode}'")
        self.interface = interface
        # Fresh event/queue per run so a still-blocked old capture thread can never feed a new session.
        self.stop_event = threading.Event()
        self.queue = asyncio.Queue(maxsize=10000)
        loop = asyncio.get_running_loop()
        self.thread = threading.Thread(
            target=self._capture, args=(interface, loop, self.stop_event, self.queue), daemon=True)
        self.thread.start()
        await self.engine.set_mode("live", {"interface": interface, "flows": 0})
        self.consumer = asyncio.create_task(self._consume())

    def _capture(self, interface: str, loop: asyncio.AbstractEventLoop, stop_event: threading.Event,
                 queue: asyncio.Queue):
        try:
            from nfstream import NFStreamer
            streamer = NFStreamer(source=interface, statistical_analysis=True,
                                  idle_timeout=15, active_timeout=60, n_meters=1)
            for flow in streamer:
                if stop_event.is_set():
                    break
                loop.call_soon_threadsafe(self._enqueue, queue, map_flow(flow))
        except Exception as e:
            log.exception("Live capture failed")
            loop.call_soon_threadsafe(self._enqueue, queue, {"__error__": str(e)})

    @staticmethod
    def _enqueue(queue: asyncio.Queue, row: dict):
        try:
            queue.put_nowait(row)
        except asyncio.QueueFull:
            pass  # drop under overload rather than blocking the capture thread

    async def _consume(self):
        total = 0
        try:
            while True:
                row = await self.queue.get()
                batch = [row]
                await asyncio.sleep(0.3)  # micro-batching
                while not self.queue.empty() and len(batch) < 500:
                    batch.append(self.queue.get_nowait())
                errors = [r for r in batch if "__error__" in r]
                if errors:
                    await self.engine.hub.broadcast({"type": "error", "data": f"Live capture failed: {errors[0]['__error__']}"})
                    break
                await self.engine.process(pd.DataFrame(batch), "live")
                total += len(batch)
                self.engine.detail = {"interface": self.interface, "flows": total}
        except asyncio.CancelledError:
            raise
        finally:
            await self.engine.set_mode("idle")

    async def stop(self):
        self.stop_event.set()  # the capture thread exits on its next exported flow
        if self.running:
            self.consumer.cancel()
            try:
                await self.consumer
            except asyncio.CancelledError:
                pass
