"""Step 5 -- past procurements and reusable clauses, plus this draft's use of them.

FOUR TABLES, AND THE SPLIT IS THE POINT.

``past_procurements`` and ``reference_clauses`` are a *shared corpus*: the same tender
is a useful precedent for hundreds of drafts, and the same GFR clause gets reused
across all of them. They are keyed by their own real-world identity
(``tender_reference``, clause locator) and carry nothing draft-specific.

``draft_reference_procurements`` and ``draft_reference_clauses`` are where anything
per-draft lives: the relevance score, the rationale, and the user's include/exclude
toggle. Relevance is computed *against this draft's* title, sector, and value -- a
``relevance_pct`` column on ``past_procurements`` would be one global number
pretending to be per-draft, and the second draft to look at the same precedent would
overwrite the first one's score.
"""

from __future__ import annotations

import uuid
from datetime import date, datetime
from decimal import Decimal
from typing import TYPE_CHECKING, Any

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Identity,
    Index,
    Numeric,
    SmallInteger,
    String,
    Text,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, TimestampMixin
from app.models.enums import ReferenceStrength, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.knowledge_base import KnowledgeBase
    from app.models.user import User


class PastProcurement(TimestampMixin, Base):
    """A historical tender usable as a precedent.

    INTEGER identity, not UUID: this is catalogue data loaded in bulk from portals and
    read constantly, so index locality matters and there is no distributed-generation
    problem to solve.
    """

    __tablename__ = "past_procurements"

    id: Mapped[int] = mapped_column(Identity(), primary_key=True)

    tender_reference: Mapped[str] = mapped_column(String(64), nullable=False, unique=True)
    """The real-world reference. UNIQUE and non-null because it is this row's identity:
    re-importing the same tender must update it, not create a duplicate precedent.
    """

    title: Mapped[str] = mapped_column(String(500), nullable=False)
    authority: Mapped[str | None] = mapped_column(String(255), nullable=True)
    value_crore: Mapped[Decimal | None] = mapped_column(Numeric(14, 2), nullable=True)
    award_year: Mapped[int | None] = mapped_column(SmallInteger, nullable=True)
    corrigendum_date: Mapped[date | None] = mapped_column(Date, nullable=True)

    key_reference_points: Mapped[list[Any] | None] = mapped_column(JSONB, nullable=True)

    source_url: Mapped[str | None] = mapped_column(Text, nullable=True)

    clauses: Mapped[list[ReferenceClause]] = relationship(back_populates="procurement")

    __table_args__ = (
        CheckConstraint("value_crore IS NULL OR value_crore >= 0", name="value_non_negative"),
        CheckConstraint(
            "award_year IS NULL OR award_year BETWEEN 1950 AND 2100", name="award_year_plausible"
        ),
        Index("ix_past_procurements_authority", "authority"),
        Index("ix_past_procurements_award_year", "award_year"),
    )


class ReferenceClause(TimestampMixin, Base):
    """One reusable clause, either from a past procurement or from a framework.

    Both parents are nullable and independent: a clause may come from a specific tender
    (``procurement_id``), from a rulebook (``knowledge_base_id``), or from both -- a GFR
    clause as it was actually worded in a particular tender. Requiring exactly one would
    force that third, most useful case into a duplicate row.
    """

    __tablename__ = "reference_clauses"

    id: Mapped[int] = mapped_column(Identity(), primary_key=True)

    procurement_id: Mapped[int | None] = mapped_column(
        ForeignKey("past_procurements.id", ondelete="CASCADE"), nullable=True
    )
    knowledge_base_id: Mapped[int | None] = mapped_column(
        ForeignKey("knowledge_bases.id", ondelete="RESTRICT"), nullable=True
    )

    clause_locator: Mapped[str | None] = mapped_column(String(128), nullable=True)
    """Human citation handle -- "Rule 149", "Clause 4.2.1". Free text, not parsed: every
    authority numbers its documents differently and a structured (chapter, section,
    sub) split would fit some and mangle the rest.
    """

    title: Mapped[str] = mapped_column(String(500), nullable=False)
    body: Mapped[str] = mapped_column(Text, nullable=False)
    clause_category: Mapped[str | None] = mapped_column(String(64), nullable=True)
    """Eligibility, evaluation, payment terms... A plain VARCHAR rather than a lookup:
    the corpus is imported, so this arrives as whatever label the source used, and a FK
    would reject an import over an unseen category.
    """

    procurement: Mapped[PastProcurement | None] = relationship(back_populates="clauses")
    knowledge_base: Mapped[KnowledgeBase | None] = relationship()

    __table_args__ = (
        CheckConstraint(
            "procurement_id IS NOT NULL OR knowledge_base_id IS NOT NULL",
            name="clause_requires_a_source",
        ),
        Index("ix_reference_clauses_procurement_id", "procurement_id"),
        Index("ix_reference_clauses_knowledge_base_id", "knowledge_base_id"),
        Index("ix_reference_clauses_clause_category", "clause_category"),
    )


class DraftReferenceProcurement(Base):
    """A precedent matched to this draft, and whether the user kept it."""

    __tablename__ = "draft_reference_procurements"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), primary_key=True
    )
    procurement_id: Mapped[int] = mapped_column(
        ForeignKey("past_procurements.id", ondelete="RESTRICT"), primary_key=True
    )

    relevance_pct: Mapped[Decimal | None] = mapped_column(Numeric(5, 2), nullable=True)
    match_rationale: Mapped[str | None] = mapped_column(Text, nullable=True)

    is_included: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true")
    """The card's toggle. A row exists for every *matched* precedent, included or not,
    so deselecting is recorded rather than inferred from absence -- otherwise a
    re-match would helpfully restore everything the user just dismissed.
    """
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )

    draft: Mapped[Draft] = relationship(back_populates="reference_procurements")
    procurement: Mapped[PastProcurement] = relationship(lazy="joined")

    __table_args__ = (
        CheckConstraint(
            "relevance_pct IS NULL OR (relevance_pct >= 0 AND relevance_pct <= 100)",
            name="relevance_pct_in_range",
        ),
        Index("ix_draft_reference_procurements_procurement_id", "procurement_id"),
    )


class DraftReferenceClause(Base):
    """A clause offered to this draft, and whether the user selected it.

    These feed Step 6 generation: the selected clauses are the source material the
    generated document cites.
    """

    __tablename__ = "draft_reference_clauses"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), primary_key=True
    )
    clause_id: Mapped[int] = mapped_column(
        ForeignKey("reference_clauses.id", ondelete="RESTRICT"), primary_key=True
    )

    strength: Mapped[ReferenceStrength | None] = mapped_column(
        check_enum(ReferenceStrength, length=16), nullable=True
    )
    is_selected: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false")
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )

    draft: Mapped[Draft] = relationship(back_populates="reference_clauses")
    clause: Mapped[ReferenceClause] = relationship(lazy="joined")

    __table_args__ = (Index("ix_draft_reference_clauses_clause_id", "clause_id"),)
