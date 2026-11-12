"""``draft_activity_log`` -- append-only history of everything done to a draft.

ONE TABLE SERVES THREE UI PROMISES. Step 7 says "Audit trail captures every
decision"; Step 8 offers "View Update Log"; Step 8's summary panel needs Created On,
Last Updated, and Drafted By. All three are the same data read three ways, so there
is one table rather than an audit table plus an activity feed plus three columns.

APPEND-ONLY, AND THEREFORE NO ``updated_at`` AND NO SOFT DELETE. A log row that can
be edited is not evidence. Nothing in the application updates or deletes here; that
is a service-layer discipline, backed by a DB grant if this ever needs to survive a
compromised app role.

``event_type`` IS A PLAIN VARCHAR, deliberately -- no enum, no CHECK. Every feature
that ships adds an event type, and a CHECK here would mean a migration per feature on
the one table that only ever grows. The constant list lives in the service layer where
adding a value is one line.
"""

from __future__ import annotations

import uuid
from datetime import datetime
from typing import TYPE_CHECKING, Any

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Index, SmallInteger, String, text
from sqlalchemy.dialects.postgresql import JSONB
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base
from app.models.enums import STEP_MAX, STEP_MIN

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.user import User


class DraftActivityLog(Base):
    __tablename__ = "draft_activity_log"

    id: Mapped[int] = mapped_column(primary_key=True, autoincrement=True)
    """BIGSERIAL, not UUID. This is the one table where insert order matters and
    volume is highest: a monotonic key gives sequential index locality and a free
    total ordering for the log view, both of which UUIDv4 destroys.
    """

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False
    )
    actor_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )
    """NULL for system events -- an AI job completing, a scheduled reaper. SET NULL
    rather than RESTRICT because a deleted user must not make the log unreadable, and
    ``details`` retains the actor's name at the time either way.
    """

    event_type: Mapped[str] = mapped_column(String(64), nullable=False)
    step: Mapped[int | None] = mapped_column(SmallInteger, nullable=True)
    """Which step the event happened on. NULL for draft-level events."""

    details: Mapped[dict[str, Any]] = mapped_column(
        JSONB, nullable=False, server_default=text("'{}'::jsonb")
    )
    """Event-specific payload -- old and new value, finding id, job id.

    JSONB is right here precisely because it was wrong for step payloads: nothing
    queries this by structure, the shape differs per event type, and no FK integrity
    is wanted (a log entry about a deleted finding must still read correctly, which a
    real FK would prevent).
    """

    occurred_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=text("now()")
    )

    draft: Mapped[Draft] = relationship(back_populates="activity_log")
    actor: Mapped[User | None] = relationship()

    __table_args__ = (
        CheckConstraint(
            f"step IS NULL OR step BETWEEN {STEP_MIN} AND {STEP_MAX}", name="step_in_range"
        ),
        # The log view: one draft, newest first.
        Index("ix_draft_activity_log_draft_id_occurred_at", "draft_id", text("occurred_at DESC")),
    )
