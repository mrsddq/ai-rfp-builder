"""Steps 6 and 8 -- generated documents with versioning and per-section edits."""

from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from typing import TYPE_CHECKING, Any

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
    text,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, TimestampMixin, UUIDPKMixin
from app.models.enums import GeneratedDocumentStatus, RenderFormat, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.user import User


class GeneratedDocument(UUIDPKMixin, TimestampMixin, Base):
    """One generation run's output for one draft."""

    __tablename__ = "generated_documents"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False
    )
    version: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="1")
    """Monotonic per draft, enforced by the UNIQUE below. Assigned by the service as
    ``max(version) + 1`` inside the generating transaction.
    """

    job_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), nullable=True
    )
    """Which extraction job generated this document, if any. Stored for audit/lineage only."""
    status: Mapped[GeneratedDocumentStatus] = mapped_column(
        check_enum(GeneratedDocumentStatus),
        nullable=False,
        server_default=GeneratedDocumentStatus.GENERATING.value,
    )
    generated_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    title: Mapped[str | None] = mapped_column(String(500), nullable=True)
    """The document's own heading, which may be a formalized version of
    ``drafts.procurement_title`` rather than a copy of it.
    """

    draft: Mapped[Draft] = relationship(back_populates="generated_documents")
    sections: Mapped[list[GeneratedDocumentSection]] = relationship(
        back_populates="document",
        cascade="all, delete-orphan",
        order_by="GeneratedDocumentSection.seq",
    )
    renders: Mapped[list[DocumentRender]] = relationship(
        back_populates="document", cascade="all, delete-orphan"
    )

    __table_args__ = (
        UniqueConstraint("draft_id", "version", name="uq_generated_documents_draft_version"),
        CheckConstraint("version >= 1", name="version_positive"),
        CheckConstraint(
            "status <> 'ready' OR generated_at IS NOT NULL", name="ready_requires_generated_at"
        ),
        Index("ix_generated_documents_draft_id_version", "draft_id", text("version DESC")),
    )


class GeneratedDocumentSection(TimestampMixin, Base):
    """One section of a generated document -- the unit the user reviews and edits."""

    __tablename__ = "generated_document_sections"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)

    document_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("generated_documents.id", ondelete="CASCADE"), nullable=False
    )
    seq: Mapped[int] = mapped_column(SmallInteger, nullable=False)

    heading: Mapped[str | None] = mapped_column(String(500), nullable=True)
    body: Mapped[str] = mapped_column(Text, nullable=False)

    confidence: Mapped[Decimal | None] = mapped_column(Numeric(5, 4), nullable=True)
    """Per-section, because "edit or remove low-confidence sections" is a per-section
    instruction. A document-level average would tell the user nothing actionable.
    """

    citations: Mapped[list[Any] | None] = mapped_column(JSONB, nullable=True)
    """``[{label, knowledge_base_id?, reference_clause_id?, locator}]``.

    A DELIBERATE DEVIATION from the "no ids in JSONB" rule applied to step payloads, and
    the tradeoff is stated rather than hidden: this avoids a ``section_citations`` table
    whose only job is rendering a footnote list that is always read with its section and
    never queried independently. The cost is no FK integrity on those ids and no reverse
    lookup -- so the day someone asks "which drafts cite GFR Rule 149?", promote this to
    a real table. That question is a compliance-reporting feature, not part of the
    drafting flow.
    """

    is_edited: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false")
    is_removed: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false")
    """Removal is a flag, not a DELETE. The user removing a low-confidence section is a
    reviewable decision, and Step 7's audit trail claims to capture every decision -- a
    deleted row captures nothing.
    """

    edited_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    edited_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    document: Mapped[GeneratedDocument] = relationship(back_populates="sections")
    edited_by: Mapped[User | None] = relationship()

    __table_args__ = (
        UniqueConstraint("document_id", "seq", name="uq_generated_document_sections_doc_seq"),
        CheckConstraint("seq >= 1", name="seq_positive"),
        CheckConstraint(
            "confidence IS NULL OR (confidence >= 0 AND confidence <= 1)",
            name="confidence_in_unit_range",
        ),
        CheckConstraint("NOT is_edited OR edited_at IS NOT NULL", name="edited_requires_timestamp"),
    )


class DocumentRender(Base):
    """One rendered file for one document version -- Step 8's download buttons."""

    __tablename__ = "document_renders"

    id: Mapped[int] = mapped_column(BigInteger, primary_key=True, autoincrement=True)

    document_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("generated_documents.id", ondelete="CASCADE"), nullable=False
    )
    format: Mapped[RenderFormat] = mapped_column(check_enum(RenderFormat, length=16), nullable=False)

    storage_key: Mapped[str] = mapped_column(Text, nullable=False, unique=True)
    size_bytes: Mapped[int] = mapped_column(BigInteger, nullable=False)

    checksum_sha256: Mapped[str | None] = mapped_column(String(64), nullable=True)
    """Stored here, unlike on ``brief_uploads`` where a checksum was declined as
    speculative. The difference is the product: Step 8's UI names SHA-256 as an
    integrity guarantee to the user, which makes it a requirement rather than an idea.
    """

    rendered_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )

    document: Mapped[GeneratedDocument] = relationship(back_populates="renders")

    __table_args__ = (
        UniqueConstraint("document_id", "format", name="uq_document_renders_document_format"),
        CheckConstraint("size_bytes > 0", name="size_bytes_positive"),
        CheckConstraint(
            "checksum_sha256 IS NULL OR checksum_sha256 ~ '^[0-9a-f]{64}$'",
            name="checksum_is_lowercase_hex",
        ),
    )
