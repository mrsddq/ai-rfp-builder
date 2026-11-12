"""Step 7 compliance findings."""

from __future__ import annotations

from typing import TYPE_CHECKING

from sqlalchemy import ForeignKey
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, TimestampMixin, UUIDPKMixin

if TYPE_CHECKING:
    from app.models.draft import Draft


class DraftCompliance(Base, UUIDPKMixin, TimestampMixin):
    """Compliance findings for a draft at a point in time.

    Nullable fields (description, recc_validation) are nullable only because
    findings accumulate over time and some fields may not be populated until
    extracted/reviewed.
    """

    __tablename__ = "draft_compliances"

    draft_id: Mapped[str] = mapped_column(
        ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False, index=True
    )
    description: Mapped[str | None] = mapped_column(nullable=True)
    recc_validation: Mapped[str | None] = mapped_column(nullable=True)
    status: Mapped[str] = mapped_column(nullable=False, default="open")

    # Relationships
    draft: Mapped[Draft] = relationship(
        "Draft",
        back_populates="compliance_findings",
        foreign_keys=[draft_id],
    )

    def __repr__(self) -> str:
        return f"<DraftCompliance(id={self.id}, draft_id={self.draft_id}, status={self.status})>"
