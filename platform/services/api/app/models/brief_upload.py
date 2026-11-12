"""``brief_uploads`` -- Step 1's uploaded files.

NAMING: never "documents". That word is overloaded three ways in this product (Step
2's document type and template, Step 6's generated document, Step 8's renders), so
the bare noun is banned from tables and modules.

WHAT IS NOT ENFORCED HERE, ON PURPOSE:

* The 5 MB limit and the PDF/JPG/PNG allowlist are product policies that will change
  (someone will want DOCX, or 10 MB). As CHECK constraints each change would be a
  migration on a growing table. They live in ``settings`` and are enforced at the
  multipart boundary, before bytes reach disk. Only ``size_bytes > 0`` is a true
  invariant.
* "``upload`` mode implies at least one file" is cross-row and cannot be a table
  CHECK. It is a Pydantic rule on the Step 1 completion transition.
"""

from __future__ import annotations

import uuid
from typing import TYPE_CHECKING

from sqlalchemy import BigInteger, CheckConstraint, ForeignKey, Index, String, Text, text
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, SoftDeleteMixin, TimestampMixin, UUIDPKMixin
from app.models.enums import UploadValidationStatus, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft
    from app.models.user import User


class BriefUpload(UUIDPKMixin, TimestampMixin, SoftDeleteMixin, Base):
    """One uploaded brief file.
    """

    __tablename__ = "brief_uploads"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False
    )
    uploaded_by_id: Mapped[uuid.UUID | None] = mapped_column(
        PGUUID(as_uuid=True), ForeignKey("users.id", ondelete="SET NULL"), nullable=True
    )

    original_filename: Mapped[str] = mapped_column(String(255), nullable=False)

    content_type: Mapped[str] = mapped_column(String(127), nullable=False)
    size_bytes: Mapped[int] = mapped_column(BigInteger, nullable=False)

    storage_key: Mapped[str] = mapped_column(Text, nullable=False, unique=True)

    validation_status: Mapped[UploadValidationStatus] = mapped_column(
        check_enum(UploadValidationStatus, length=16),
        nullable=False,
        server_default=UploadValidationStatus.PENDING.value,
    )
    validation_failure_reason: Mapped[str | None] = mapped_column(Text, nullable=True)

    draft: Mapped[Draft] = relationship(back_populates="brief_uploads")
    uploaded_by: Mapped[User | None] = relationship()

    __table_args__ = (
        CheckConstraint("size_bytes > 0", name="size_bytes_positive"),
        CheckConstraint(
            "validation_status <> 'invalid' OR validation_failure_reason IS NOT NULL",
            name="invalid_requires_reason",
        ),
        # Step 1's file list: live uploads for one draft, oldest first.
        Index(
            "ix_brief_uploads_draft_id_created_at",
            "draft_id",
            "created_at",
            postgresql_where=text("deleted_at IS NULL"),
        ),
    )
