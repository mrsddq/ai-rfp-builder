"""Step 2's template catalogue and the per-draft template selection.

Two tables:

1. ``document_templates`` -- the catalogue of available templates (built-ins + uploads)
2. ``draft_templates`` -- the single template chosen for a draft (one-to-one)

Note the naming: bare ``templates`` would collide with Jinja and FastAPI.
"""

from __future__ import annotations

import uuid
from typing import TYPE_CHECKING

from sqlalchemy import Boolean, ForeignKey, Index, SmallInteger, String, Text
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, LookupMixin, TimestampMixin, UUIDPKMixin
from app.models.enums import EvaluationMethod, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.lookups import DocumentType
    from app.models.user import User


class DocumentTemplate(LookupMixin, TimestampMixin, Base):
    """The catalogue of available templates.

    Built-ins and user-uploaded templates share this table because Step 2 lists them
    in one picker -- ``Upload Template`` adds a row the user can select immediately.
    """

    __tablename__ = "document_templates"

    document_type_id: Mapped[int | None] = mapped_column(
        SmallInteger, ForeignKey("document_types.id", ondelete="RESTRICT"), nullable=True
    )
    """Which document type this template is for.

    Nullable: a generic template that suits any type is plausible, and a NULL here
    reads as "applies to all" rather than needing a second join table.
    """

    authority: Mapped[str | None] = mapped_column(String(255), nullable=True)
    """The issuing body shown under the template name in the picker (GFR, CVC, ...)."""

    description: Mapped[str | None] = mapped_column(Text, nullable=True)
    version: Mapped[str | None] = mapped_column(String(32), nullable=True)

    is_builtin: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true")
    """Distinguishes the seeded catalogue from user uploads *cheaply*.
    """

    uploaded_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    storage_key: Mapped[str | None] = mapped_column(Text, nullable=True)

    document_type: Mapped[DocumentType | None] = relationship(lazy="joined")
    uploaded_by: Mapped[User | None] = relationship()

    __table_args__ = (
        Index("ix_document_templates_document_type_id", "document_type_id"),
        Index("ix_document_templates_is_builtin", "is_builtin"),
    )


class DraftTemplate(UUIDPKMixin, TimestampMixin, Base):
    """The single template chosen for one draft. One-to-one.
    """

    __tablename__ = "draft_templates"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True),
        ForeignKey("drafts.id", ondelete="CASCADE"),
        unique=True,
        nullable=False,
    )
    """UNIQUE ensures one-to-one -- a draft can only have one chosen template."""

    template_id: Mapped[int] = mapped_column(
        SmallInteger, ForeignKey("document_templates.id", ondelete="RESTRICT"), nullable=False
    )
    was_recommended: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="false")
    selected_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    evaluation_method: Mapped[EvaluationMethod | None] = mapped_column(
        check_enum(EvaluationMethod), nullable=True
    )
    draft: Mapped[Draft] = relationship(back_populates="draft_template")
    template: Mapped[DocumentTemplate] = relationship(lazy="joined")
    selected_by: Mapped[User | None] = relationship()

    __table_args__ = (Index("ix_draft_templates_template_id", "template_id"),)
