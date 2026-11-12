from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from typing import TYPE_CHECKING

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    SmallInteger,
    String,
    Text,
    text,
)
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, SoftDeleteMixin, TimestampMixin, UUIDPKMixin
from app.models.enums import (
    GEO_SCOPE_PG,
    STEP_MAX,
    STEP_MIN,
    DraftStatus,
    GeoScope,
    check_enum,
)

if TYPE_CHECKING:
    from app.models.activity import DraftActivityLog
    from app.models.brief_upload import BriefUpload
    from app.models.compliance import DraftCompliance
    from app.models.generated_document import GeneratedDocument
    from app.models.knowledge_base import DraftKnowledgeBase
    from app.models.lookups import Category, DocumentType, Ministry, ProcurementPlatform, Sector
    from app.models.reference import DraftReferenceClause, DraftReferenceProcurement
    from app.models.requirement import DraftRequirementQuestion
    from app.models.step_state import DraftStepState
    from app.models.template import DocumentTemplate, DraftTemplate
    from app.models.user import User


class Draft(UUIDPKMixin, TimestampMixin, SoftDeleteMixin, Base):
    __tablename__ = "drafts"

    created_by_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True),
        ForeignKey("users.id", ondelete="RESTRICT"),
        nullable=False,
    )

    status: Mapped[DraftStatus] = mapped_column(
        check_enum(DraftStatus), nullable=False, server_default=DraftStatus.DRAFT.value
    )

    current_step: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="1")
    """The resumability field: where the user left off, restored on re-entry."""

    brief_text: Mapped[str | None] = mapped_column(Text, nullable=True)

    # --- Step 1: metadata ---
    procurement_title: Mapped[str | None] = mapped_column(String(500), nullable=True)
    ministry_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("ministries.id", ondelete="RESTRICT"), nullable=True
    )
    sector_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("sectors.id", ondelete="RESTRICT"), nullable=True
    )
    estimated_value_crore: Mapped[Decimal | None] = mapped_column(Numeric(14, 2), nullable=True)
    platform_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("procurement_platforms.id", ondelete="RESTRICT"), nullable=True
    )
    geo_scope: Mapped[GeoScope | None] = mapped_column(GEO_SCOPE_PG, nullable=True)
    category_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("categories.id", ondelete="RESTRICT"), nullable=True
    )

    # --- Step 2: Document & Template ---
    document_type_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("document_types.id", ondelete="RESTRICT"), nullable=True
    )

    # --- Timestamps ---
    last_autosaved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )

    processed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    """When Step 7's final processing completed -- the moment ``tender_reference`` was
    minted. Distinct from ``finalized_at``, which is the user's Step 8 sign-off.
    """

    tender_reference: Mapped[str | None] = mapped_column(String(64), nullable=True)
    """Minted when Step 7 processing completes (see ``processed_at``). NULL for the
    whole wizard before then -- see ``PROCESSING_STEP``/``DELIVERY_STEP`` in enums.py.
    """

    finalized_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    # --- Relationships ---
    created_by: Mapped[User] = relationship(back_populates="drafts", foreign_keys=[created_by_id])
    ministry: Mapped[Ministry | None] = relationship(lazy="joined")
    sector: Mapped[Sector | None] = relationship(lazy="joined")
    platform: Mapped[ProcurementPlatform | None] = relationship(lazy="joined")
    category: Mapped[Category | None] = relationship(lazy="joined")
    document_type: Mapped[DocumentType | None] = relationship(lazy="joined")

    # One-to-one: the template chosen for this draft
    draft_template: Mapped[DraftTemplate | None] = relationship(
        back_populates="draft", uselist=False, cascade="all, delete-orphan"
    )

    step_states: Mapped[list[DraftStepState]] = relationship(
        back_populates="draft",
        cascade="all, delete-orphan",
        order_by="DraftStepState.step",
    )
    brief_uploads: Mapped[list[BriefUpload]] = relationship(
        back_populates="draft", cascade="all, delete-orphan"
    )
    knowledge_bases: Mapped[list[DraftKnowledgeBase]] = relationship(
        back_populates="draft", cascade="all, delete-orphan"
    )
    requirement_questions: Mapped[list[DraftRequirementQuestion]] = relationship(
        back_populates="draft", cascade="all, delete-orphan"
    )
    reference_procurements: Mapped[list[DraftReferenceProcurement]] = relationship(
        back_populates="draft", cascade="all, delete-orphan"
    )
    reference_clauses: Mapped[list[DraftReferenceClause]] = relationship(
        back_populates="draft", cascade="all, delete-orphan"
    )
    generated_documents: Mapped[list[GeneratedDocument]] = relationship(
        back_populates="draft",
        cascade="all, delete-orphan",
        order_by="GeneratedDocument.version.desc()",
    )
    activity_log: Mapped[list[DraftActivityLog]] = relationship(
        back_populates="draft",
        cascade="all, delete-orphan",
        order_by="DraftActivityLog.occurred_at.desc()",
    )
    compliance_findings: Mapped[list[DraftCompliance]] = relationship(
        back_populates="draft",
        cascade="all, delete-orphan",
    )

    __table_args__ = (
        CheckConstraint(
            f"current_step BETWEEN {STEP_MIN} AND {STEP_MAX}",
            name="current_step_in_range",
        ),
        CheckConstraint(
            "estimated_value_crore IS NULL OR estimated_value_crore >= 0",
            name="estimated_value_non_negative",
        ),
        CheckConstraint(
            """
            status <> 'finalized' OR (
                procurement_title     IS NOT NULL
            AND estimated_value_crore IS NOT NULL
            AND sector_id             IS NOT NULL
            AND platform_id           IS NOT NULL
            AND geo_scope             IS NOT NULL
            AND category_id           IS NOT NULL
            AND document_type_id      IS NOT NULL
            AND tender_reference      IS NOT NULL
            AND finalized_at          IS NOT NULL
            )
            """,
            name="finalized_requires_complete_draft",
        ),
        CheckConstraint(
            "(tender_reference IS NULL) = (processed_at IS NULL)",
            name="tender_reference_accompanies_processing",
        ),
        Index(
            "uq_drafts_tender_reference",
            "tender_reference",
            unique=True,
            postgresql_where=text("tender_reference IS NOT NULL"),
        ),
        Index(
            "ix_drafts_created_by_id_updated_at",
            "created_by_id",
            text("updated_at DESC"),
            postgresql_where=text("deleted_at IS NULL"),
        ),
        Index("ix_drafts_status", "status", postgresql_where=text("deleted_at IS NULL")),
        Index("ix_drafts_ministry_id", "ministry_id"),
        Index("ix_drafts_sector_id", "sector_id"),
        Index("ix_drafts_platform_id", "platform_id"),
        Index("ix_drafts_category_id", "category_id"),
        Index("ix_drafts_document_type_id", "document_type_id"),
    )
