"""Brief upload schemas."""

from __future__ import annotations

from datetime import datetime
from uuid import UUID

from pydantic import ConfigDict

from app.schemas.base import ORMModel


class BriefUploadRead(ORMModel):
    """Brief upload response after upload."""

    id: UUID
    draft_id: UUID
    storage_key: str
    original_filename: str
    content_type: str
    size_bytes: int
    validation_status: str
    validation_failure_reason: str | None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)
