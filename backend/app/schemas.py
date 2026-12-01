from typing import Any

from pydantic import BaseModel, Field


class FlowMetadata(BaseModel):
    src_ip: str | None = None
    dst_ip: str | None = None
    src_port: int | None = Field(default=None, ge=0, le=65535)
    dst_port: int | None = Field(default=None, ge=0, le=65535)


class PredictRequest(BaseModel):
    features: dict[str, Any]
    metadata: FlowMetadata | None = None
    store: bool = True


class ReplayStart(BaseModel):
    speed: float = Field(default=50, ge=1, le=5000, description="flows per second")
    loop: bool = False


class LiveStart(BaseModel):
    interface: str = Field(min_length=1)
