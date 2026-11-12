"""Step 4 -- the AI's requirement questions and the user's answers.
"""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import TYPE_CHECKING, Any

from sqlalchemy import (
    CheckConstraint,
    DateTime,
    ForeignKey,
    Index,
    SmallInteger,
    String,
    Text,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, TimestampMixin, UUIDPKMixin

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.user import User


class DraftRequirementQuestion(UUIDPKMixin, TimestampMixin, Base):
    """One question in the Step 4 conversation, with its answer if given."""

    __tablename__ = "draft_requirement_questions"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False
    )
    round_number: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="1")

    question_text: Mapped[str] = mapped_column(Text, nullable=False)
    help_text: Mapped[str | None] = mapped_column(Text, nullable=True)

    suggested_options: Mapped[list[Any] | None] = mapped_column(JSONB, nullable=True)

    answer_text: Mapped[str | None] = mapped_column(Text, nullable=True)

    selected_option: Mapped[str | None] = mapped_column(String(255), nullable=True)

    answered_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    answered_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )

    draft: Mapped[Draft] = relationship(back_populates="requirement_questions")
    answered_by: Mapped[User | None] = relationship()
