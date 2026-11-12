"""Step 7 compliance findings schemas."""

from __future__ import annotations

from datetime import datetime
from uuid import UUID

from pydantic import ConfigDict

from app.schemas.base import ORMModel, StrictModel


class ComplianceFindingRead(ORMModel):
    """A single compliance finding for a draft."""

    id: UUID
    draft_id: UUID
    description: str | None = None
    recc_validation: str | None = None
    status: str
    created_at: datetime
    updated_at: datetime

    model_config = ConfigDict(from_attributes=True)


class ComplianceReportRead(ORMModel):
    """Summary of all compliance findings for a draft."""

    draft_id: UUID
    findings: list[ComplianceFindingRead]
    total_count: int
    open_count: int

    model_config = ConfigDict(from_attributes=True)


class FindingResolve(StrictModel):
    """Resolve a single compliance finding."""

    finding_id: UUID
    status: str
    resolution_notes: str | None = None
