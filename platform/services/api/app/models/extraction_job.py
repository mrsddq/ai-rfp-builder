"""Extraction job tracking for async file processing."""

from __future__ import annotations

import uuid
from datetime import datetime

from sqlalchemy import JSON, ForeignKey, String, Text
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, TimestampMixin, UUIDPKMixin


class ExtractionJob(Base, UUIDPKMixin, TimestampMixin):
    """Track extraction + AI validation progress for a file upload batch.

    This table exists so the client can poll progress without blocking
    the request. Extraction service updates this row as it processes,
    backend broadcasts updates to client via SSE.
    """

    __tablename__ = "extraction_jobs"

    draft_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("drafts.id", ondelete="CASCADE"), nullable=False
    )

    status: Mapped[str] = mapped_column(
        String(32),
        nullable=False,
        default="pending",
        # pending → extracting → validating → complete
        # or → failed at any stage
    )

    current_stage: Mapped[str | None] = mapped_column(String(128))
    """Human-readable: 'Uploading files', 'Extracting text', 'Validating AI', etc."""

    progress_pct: Mapped[int] = mapped_column(default=0)
    """0-100, updated as stages complete."""

    storage_keys: Mapped[list[str]] = mapped_column(JSON, default=[])
    """S3 storage keys being processed (the brief upload file keys)."""

    extraction_result: Mapped[dict | None] = mapped_column(JSON)
    """Raw extraction service response: {documents, total_files, successful_extractions, processing_time_seconds}."""

    ai_suggestions: Mapped[dict | None] = mapped_column(JSON)
    """Validated AI field suggestions: {field_name: {matched_value, matched_id, confidence}, ...}."""

    ai_response: Mapped[dict | None] = mapped_column(JSON)
    """Raw, unmodified AI service response: {fields: {...}, processing_time_seconds}."""

    error_message: Mapped[str | None] = mapped_column(Text)
    """If status='failed', the reason why."""

    celery_task_id: Mapped[str | None] = mapped_column(String(255), unique=True)
    """Celery task ID for tracing/cancellation."""

    def to_dict(self) -> dict:
        """Serialize for SSE responses."""
        return {
            "job_id": str(self.id),
            "draft_id": str(self.draft_id),
            "status": self.status,
            "current_stage": self.current_stage,
            "progress_pct": self.progress_pct,
            "extraction_result": self.extraction_result,
            "ai_suggestions": self.ai_suggestions,
            "ai_response": self.ai_response,
            "error_message": self.error_message,
        }
