"""S3-based brief upload endpoints for Step 1."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import and_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.db.session import get_db
from app.models import BriefUpload, Draft
from app.models.enums import UploadValidationStatus
from app.schemas.brief_upload_s3 import (
    BriefUploadS3Read,
    ConfirmRequest,
    PresignRequest,
    PresignResponse,
    PresignedFile,
)
from app.services.file_validation import validate_magic_bytes
from app.services.s3_client import get_s3_client

router = APIRouter(prefix="/drafts", tags=["brief-uploads-s3"])


@router.post("/{draft_id}/brief-uploads/presign", response_model=PresignResponse)
async def presign_upload(
    draft_id: str,
    payload: PresignRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> PresignResponse:
    """Generate pre-signed PUT URLs for brief file uploads.

    Stateless — does NOT create a DB row. URLs expire in 15 minutes.
    Validates content_type against allowlist and rejects if > 20 files.
    """
    settings = get_settings()
    s3 = get_s3_client()

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    for file in payload.files:
        if file.content_type not in settings.allowed_upload_mime_types:
            raise HTTPException(
                status_code=400,
                detail=f"File type '{file.content_type}' not allowed",
            )

    presigned_files = []
    for file in payload.files:
        storage_key = f"drafts/{draft_id}/brief/{uuid.uuid4()}/{_sanitize_filename(file.filename)}"
        upload_url = s3.generate_presigned_put_url(
            storage_key, file.content_type, settings.s3_presigned_expiry_seconds
        )
        presigned_files.append(
            PresignedFile(
                storage_key=storage_key,
                upload_url=upload_url,
                expires_in=settings.s3_presigned_expiry_seconds,
            )
        )

    return PresignResponse(files=presigned_files)


@router.post("/{draft_id}/brief-uploads/confirm", response_model=BriefUploadS3Read)
async def confirm_upload(
    draft_id: str,
    payload: ConfirmRequest,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> BriefUploadS3Read:
    """Confirm upload and create BriefUpload row.

    Verifies object exists in S3, reads metadata, validates magic bytes,
    and creates the DB row with appropriate validation_status.
    """
    s3 = get_s3_client()

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    obj_meta = s3.head_object(payload.storage_key)
    if obj_meta is None:
        raise HTTPException(
            status_code=400,
            detail="File not found in storage. Did upload complete?",
        )

    content_type = obj_meta["content_type"]
    size_bytes = obj_meta["size_bytes"]

    try:
        file_bytes = s3.get_object_bytes(payload.storage_key, num_bytes=512)
    except Exception as e:
        raise HTTPException(status_code=500, detail=f"Failed to read object: {str(e)}")

    is_valid, failure_reason = validate_magic_bytes(file_bytes, content_type)

    validation_status = (
        UploadValidationStatus.VALID
        if is_valid
        else UploadValidationStatus.INVALID
    )

    upload = BriefUpload(
        id=uuid.uuid4(),
        draft_id=uuid.UUID(draft_id),
        uploaded_by_id=draft.created_by_id,
        original_filename=payload.original_filename,
        content_type=content_type,
        size_bytes=size_bytes,
        storage_key=payload.storage_key,
        validation_status=validation_status,
        validation_failure_reason=failure_reason,
    )

    db.add(upload)
    await db.commit()
    await db.refresh(upload)

    return BriefUploadS3Read.model_validate(upload)


@router.get("/{draft_id}/brief-uploads", response_model=list[BriefUploadS3Read])
async def list_brief_uploads(
    draft_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> list[BriefUploadS3Read]:
    """List non-deleted brief uploads for a draft, oldest first."""

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    result = await db.execute(
        select(BriefUpload)
        .where(
            and_(
                BriefUpload.draft_id == uuid.UUID(draft_id),
                BriefUpload.deleted_at.is_(None),
            )
        )
        .order_by(BriefUpload.created_at)
    )

    uploads = result.scalars().all()
    return [BriefUploadS3Read.model_validate(u) for u in uploads]


@router.delete("/{draft_id}/brief-uploads/{upload_id}")
async def soft_delete_upload(
    draft_id: str,
    upload_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
) -> dict:
    """Soft-delete a brief upload (set deleted_at, do NOT touch S3)."""

    result = await db.execute(
        select(BriefUpload).where(
            and_(
                BriefUpload.id == uuid.UUID(upload_id),
                BriefUpload.draft_id == uuid.UUID(draft_id),
                BriefUpload.deleted_at.is_(None),
            )
        )
    )

    upload = result.scalar_one_or_none()
    if not upload:
        raise HTTPException(status_code=404, detail="Upload not found or already deleted")

    upload.deleted_at = datetime.now(timezone.utc)
    await db.commit()

    return {"status": "deleted", "upload_id": str(upload.id)}


def _sanitize_filename(filename: str) -> str:
    """Remove path separators and suspicious characters from filename."""
    import re

    filename = filename.replace("\\", "/").split("/")[-1]
    filename = re.sub(r"[^\w.\-]", "_", filename)
    return filename[:255]
