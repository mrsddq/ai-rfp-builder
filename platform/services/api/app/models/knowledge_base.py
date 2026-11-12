"""Step 3 -- knowledge bases catalogue and per-draft selections."""

from __future__ import annotations

import uuid
from datetime import datetime
from decimal import Decimal
from typing import TYPE_CHECKING

from sqlalchemy import (
    Boolean,
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    Numeric,
    String,
    Text,
    text,
)
from sqlalchemy.dialects.postgresql import ARRAY
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, LookupMixin, TimestampMixin

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.user import User


class KnowledgeBase(LookupMixin, TimestampMixin, Base):

    __tablename__ = "knowledge_bases"

    description: Mapped[str | None] = mapped_column(Text, nullable=True)

    tags: Mapped[list[str]] = mapped_column(
        ARRAY(String(64)), nullable=False, server_default=text("'{}'::varchar[]")
    )

    detail_url: Mapped[str | None] = mapped_column(Text, nullable=True)

    __table_args__ = (
        Index("ix_knowledge_bases_tags", "tags", postgresql_using="gin"),
    )


class DraftKnowledgeBase(Base):
    """The user's Step 3 selection, plus what the AI proposed.

    Composite PK ``(draft_id, knowledge_base_id)``: a draft selects a given knowledge
    base once or not at all.
    """

    __tablename__ = "draft_knowledge_bases"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), primary_key=True
    )
    knowledge_base_id: Mapped[int] = mapped_column(
        ForeignKey("knowledge_bases.id", ondelete="RESTRICT"), primary_key=True
    )

    selected_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )

    draft: Mapped[Draft] = relationship(back_populates="knowledge_bases")
    knowledge_base: Mapped[KnowledgeBase] = relationship(lazy="joined")
    selected_by: Mapped[User | None] = relationship()
