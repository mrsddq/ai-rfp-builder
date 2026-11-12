"""Step 5 read/write models."""

from __future__ import annotations

from datetime import date
from typing import Any

from pydantic import Field

from app.models.enums import ReferenceStrength
from app.schemas.base import ORMModel, StrictModel
from app.schemas.common import Percentage, ValueInCrore


class PastProcurementRead(ORMModel):
    id: int
    tender_reference: str
    title: str
    authority: str | None
    value_crore: ValueInCrore | None
    award_year: int | None
    corrigendum_date: date | None
    key_reference_points: list[Any] | None
    source_url: str | None


class ReferenceProcurementMatchRead(PastProcurementRead):
    """A precedent card in Step 5, with this draft's match and toggle state."""

    relevance_pct: Percentage | None = None
    match_rationale: str | None = None
    is_included: bool = True


class ReferenceClauseRead(ORMModel):
    id: int
    clause_locator: str | None
    title: str
    body: str
    clause_category: str | None


class ReferenceClauseMatchRead(ReferenceClauseRead):
    is_recommended: bool = False
    strength: ReferenceStrength | None = None
    is_selected: bool = False


class ReferenceSelection(StrictModel):
    """The user's Step 5 choices, sent whole.

    Two independent sets rather than one nested structure: the screen toggles
    precedents and clauses separately, and a clause can be selected from a framework
    with no precedent behind it at all.
    """

    included_procurement_ids: list[int] = Field(default_factory=list)
    selected_clause_ids: list[int] = Field(default_factory=list)
