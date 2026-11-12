"""Step state tracking: where the user left off and their progress."""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, SmallInteger
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.enums import STEP_MAX, STEP_MIN, StepStatus, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft


class DraftStepState(Base):
    """One row per (draft, step).
    """

    __tablename__ = "draft_step_states"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), primary_key=True
    )
    step: Mapped[int] = mapped_column(SmallInteger, primary_key=True)

    status: Mapped[StepStatus] = mapped_column(
        check_enum(StepStatus), nullable=False, server_default=StepStatus.NOT_STARTED.value
    )
    completed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    last_autosaved_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
    draft: Mapped[Draft] = relationship(back_populates="step_states")

    __table_args__ = (
        CheckConstraint(f"step BETWEEN {STEP_MIN} AND {STEP_MAX}", name="step_in_range"),
    )
