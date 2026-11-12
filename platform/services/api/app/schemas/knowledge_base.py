"""Step 3 read/write models."""

from __future__ import annotations

from pydantic import Field

from app.schemas.base import ORMModel, StrictModel
from app.schemas.common import Percentage


class KnowledgeBaseRead(ORMModel):
    """One card in the Step 3 catalogue."""

    id: int
    code: str
    name: str
    authority: str | None
    description: str | None
    tags: list[str] = Field(default_factory=list)
    detail_url: str | None


class KnowledgeBaseMatchRead(KnowledgeBaseRead):
    """A catalogue row plus this draft's match and selection state.

    The match fields are per-draft, which is why they arrive flattened onto the card
    rather than as a global property of the knowledge base.
    """
    was_recommended: bool = False
    is_selected: bool = False


class KnowledgeBaseSelection(StrictModel):
    knowledge_base_ids: list[int] = Field(default_factory=list)
