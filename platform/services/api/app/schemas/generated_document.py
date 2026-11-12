"""Steps 6 and 8 read/write models."""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import Any

from pydantic import Field, computed_field

from app.models.enums import GeneratedDocumentStatus, RenderFormat
from app.schemas.base import ORMModel, StrictModel
from app.schemas.common import Confidence


class SectionRead(ORMModel):
    id: int
    seq: int
    heading: str | None
    body: str
    confidence: Confidence | None
    citations: list[Any] | None
    is_edited: bool
    is_removed: bool
    edited_at: datetime | None


class GeneratedDocumentRead(ORMModel):
    """One version of the generated document, with its sections."""

    id: uuid.UUID
    version: int
    status: GeneratedDocumentStatus
    title: str | None
    generated_at: datetime | None
    sections: list[SectionRead] = Field(default_factory=list)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def low_confidence_count(self) -> int:
        """Backs "edit or remove low-confidence sections".

        The 0.7 threshold is a display heuristic and lives here rather than in the
        database, where changing it would be a migration.
        """
        return sum(
            1 for s in self.sections if not s.is_removed and s.confidence is not None
            and float(s.confidence) < 0.7
        )


class SectionUpdate(StrictModel):
    """Editing or removing one section.

    ``is_removed`` is a field the user sets, not a DELETE the client implies -- the
    section stays for the audit trail either way.
    """

    heading: str | None = Field(default=None, max_length=500)
    body: str | None = None
    is_removed: bool | None = None


class DocumentRenderRead(ORMModel):
    """One download button in Step 8."""

    id: int
    format: RenderFormat
    size_bytes: int
    checksum_sha256: str | None
    rendered_at: datetime
    """``storage_key`` is deliberately absent -- an internal handle, same reasoning as
    on ``BriefUploadRead``. Bytes are served through an endpoint that authorizes the
    parent draft.
    """


class RenderRequest(StrictModel):
    formats: list[RenderFormat] = Field(default_factory=lambda: [RenderFormat.PDF])
