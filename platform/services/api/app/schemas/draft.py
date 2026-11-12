"""Draft read/write models.

``DraftRead`` is what the wizard loads on resume: confirmed values, plus
``current_step`` and the 8 step states, so the step indicator and the "1 of 8 steps
complete" line render without a second round trip.
"""

from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import ConfigDict, Field, computed_field

from app.models.enums import (
    STEP_MAX,
    DraftStatus,
    GeoScope,
    StepStatus,
)
from app.schemas.base import ORMModel, StrictModel
from app.schemas.brief_upload import BriefUploadRead
from app.schemas.common import ValueInCrore
from app.schemas.lookup import DocumentTemplateRead, LookupRead
from app.schemas.user import UserSummary


class DraftCreate(StrictModel):
    """Create a new draft. Everything else arrives via autosave."""

    created_by_id: uuid.UUID
    procurement_title: str | None = Field(default=None, max_length=500)


class StepStateRead(ORMModel):
    """Status only -- there is no payload.

    An earlier version carried ``payload`` and ``payload_version`` here, when Steps 2-8
    were going to be generic JSONB. They have real tables now, so a payload would be a
    second copy of the same data with no validation.
    """

    step: int
    status: StepStatus
    completed_at: datetime | None
    last_autosaved_at: datetime | None


class DraftProgressRead(ORMModel):
    """Backs the step indicator and "N of 8 steps complete"."""

    current_step: int
    steps: list[StepStateRead]

    @computed_field  # type: ignore[prop-decorator]
    @property
    def completed_count(self) -> int:
        return sum(1 for s in self.steps if s.status == StepStatus.COMPLETED)

    @computed_field  # type: ignore[prop-decorator]
    @property
    def total_steps(self) -> int:
        return STEP_MAX


class DraftSummaryRead(ORMModel):
    """Row in the dashboard list."""

    id: uuid.UUID
    tender_reference: str | None
    procurement_title: str | None
    status: DraftStatus
    current_step: int
    estimated_value_crore: ValueInCrore | None
    ministry: LookupRead | None
    sector: LookupRead | None
    last_autosaved_at: datetime | None
    updated_at: datetime


class DraftRead(ORMModel):
    """Full draft, as loaded when resuming the wizard."""

    id: uuid.UUID
    tender_reference: str | None
    status: DraftStatus
    current_step: int

    brief_text: str | None
    procurement_title: str | None
    estimated_value_crore: ValueInCrore | None
    geo_scope: GeoScope | None

    ministry_id: int | None
    sector_id: int | None
    platform_id: int | None
    category_id: int | None
    document_type_id: int | None

    created_by_id: uuid.UUID
    last_autosaved_at: datetime | None
    processed_at: datetime | None
    finalized_at: datetime | None
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class DraftStatusUpdate(StrictModel):
    status: DraftStatus


class StepAdvance(StrictModel):
    """Move the user's position in the wizard.

    Only ``current_step`` moves here; marking a step complete goes through the
    per-step ``STEP_COMPLETE`` validator instead, so completion can never be set by
    simply navigating.
    """

    current_step: int = Field(ge=1, le=STEP_MAX)


class ActivityLogRead(ORMModel):
    """One line in Step 8's "View Update Log" and Step 7's audit trail."""

    id: int
    event_type: str
    step: int | None
    actor: UserSummary | None
    details: dict
    occurred_at: datetime
