"""S3 presign and confirm schemas for Step 1 brief uploads."""

from __future__ import annotations

from uuid import UUID

from pydantic import ConfigDict, Field

from app.schemas.base import ORMModel, StrictModel


class PresignRequest(StrictModel):
    """Request to generate pre-signed upload URLs."""

    files: list[FileToPresign] = Field(..., max_length=20)

    class FileToPresign(StrictModel):
        filename: str
        content_type: str


class PresignedFile(StrictModel):
    """Pre-signed PUT URL for one file."""

    storage_key: str
    upload_url: str
    expires_in: int


class PresignResponse(StrictModel):
    """Response with list of pre-signed URLs."""

    files: list[PresignedFile]


class ConfirmRequest(StrictModel):
    """Confirm upload and create BriefUpload row."""

    storage_key: str
    original_filename: str


class BriefUploadS3Read(ORMModel):
    """Brief upload response after confirmation."""

    id: UUID
    draft_id: UUID
    storage_key: str
    original_filename: str
    content_type: str
    size_bytes: int
    validation_status: str
    validation_failure_reason: str | None
    created_at: str
    updated_at: str

    model_config = ConfigDict(from_attributes=True)
