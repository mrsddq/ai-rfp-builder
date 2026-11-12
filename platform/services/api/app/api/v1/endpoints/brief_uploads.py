"""Brief file upload endpoints for Step 1."""

from __future__ import annotations

import logging
import uuid
from datetime import datetime, timezone
from typing import Annotated

from fastapi import APIRouter, Depends, File, Form, HTTPException, UploadFile
from sqlalchemy import and_, select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.config import get_settings
from app.core.utils import success_response
from app.db.session import get_db
from app.models import BriefUpload, Draft
from app.models.enums import UploadValidationStatus
from app.models.extraction_job import ExtractionJob
from app.schemas.brief_upload import BriefUploadRead
from app.services.file_validation import validate_magic_bytes
from app.services.s3_client import get_s3_client

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/drafts", tags=["brief-uploads"])


@router.post("/{draft_id}/brief-uploads")
async def upload_brief_files(
    draft_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
    brief_text: Annotated[str | None, Form()] = None,
    files: Annotated[list[UploadFile], File()] = [],
):
    """Save brief text and/or upload brief files for a draft, then enqueue
    async extraction + AI suggestion via a single ExtractionJob.

    At least one of `brief_text` or `files` must be provided. If files are
    given, they're uploaded to S3, magic-byte validated, and their storage
    keys are queued for extraction. `brief_text` is saved directly onto the
    draft. Either way, one ExtractionJob is created and published to Celery,
    which extracts (if files were given) and then makes a single AI
    suggestion call with the combined brief_text + extraction result.
    Client polls /jobs/{job_id}/progress for real-time updates via
    Server-Sent Events (SSE).
    """
    settings = get_settings()
    s3 = get_s3_client()

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    has_brief_text = brief_text is not None and brief_text.strip() != ""

    if not has_brief_text and len(files) == 0:
        raise HTTPException(
            status_code=400, detail="At least one of brief_text or files must be provided"
        )

    if len(files) > 10:
        raise HTTPException(status_code=400, detail="Maximum 10 files per upload")

    if has_brief_text:
        draft.brief_text = brief_text
        await db.commit()
        await db.refresh(draft)

    uploads: list[BriefUpload] = []

    for file in files:
        if file.content_type not in settings.allowed_upload_mime_types:
            raise HTTPException(
                status_code=400,
                detail=f"File type '{file.content_type}' not allowed. Allowed: {', '.join(settings.allowed_upload_mime_types)}",
            )

        content = await file.read()

        if len(content) > settings.max_upload_bytes:
            raise HTTPException(
                status_code=400,
                detail=f"File too large. Max size: {settings.max_upload_bytes / 1024 / 1024}MB",
            )

        if len(content) == 0:
            raise HTTPException(status_code=400, detail="File is empty")

        upload_id = str(uuid.uuid4())
        storage_key = _generate_storage_key(draft_id, upload_id, file.filename or "file")
        is_valid, failure_reason = validate_magic_bytes(content, file.content_type)

        try:
            s3.upload_file(storage_key, content, file.content_type)
        except Exception as e:
            raise HTTPException(
                status_code=500, detail=f"Failed to upload to S3: {str(e)}"
            )

        validation_status = (
            UploadValidationStatus.VALID
            if is_valid
            else UploadValidationStatus.INVALID
        )

        upload = BriefUpload(
            id=uuid.UUID(upload_id),
            draft_id=uuid.UUID(draft_id),
            uploaded_by_id=draft.created_by_id,
            original_filename=file.filename or "file",
            content_type=file.content_type,
            size_bytes=len(content),
            storage_key=storage_key,
            validation_status=validation_status,
            validation_failure_reason=failure_reason,
        )

        db.add(upload)
        uploads.append(upload)

    await db.commit()

    for upload in uploads:
        await db.refresh(upload)

    valid_uploads = [u for u in uploads if u.validation_status == UploadValidationStatus.VALID]
    storage_keys = [u.storage_key for u in valid_uploads]

    job = ExtractionJob(
        draft_id=uuid.UUID(draft_id),
        status="pending",
        current_stage="Queued for processing...",
        progress_pct=0,
        storage_keys=storage_keys,
    )
    db.add(job)
    await db.commit()
    await db.refresh(job)
    job_id = str(job.id)

    try:
        from app.services.celery_tasks import extract_brief_files

        task = extract_brief_files.delay(
            job_id=job_id,
            storage_keys=storage_keys,
            draft_id=draft_id,
        )
        job.celery_task_id = task.id
        await db.commit()
        logger.info(
            f"Extraction/AI task published for draft {draft_id}: job_id={job_id}, task_id={task.id}"
        )
    except Exception as e:
        logger.error(f"Failed to publish extraction task for draft {draft_id}: {str(e)}")
        job.status = "failed"
        job.error_message = f"Failed to queue task: {str(e)}"
        await db.commit()

    return success_response(
        data={
            "brief_text": draft.brief_text,
            "uploads": [BriefUploadRead.model_validate(u).model_dump() for u in uploads],
            "job_id": job_id,
            "message": "Processing queued.",
        },
        status_code=201,
    )


@router.get("/{draft_id}/brief-uploads")
async def list_brief_uploads(
    draft_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """List non-deleted brief uploads for a draft, oldest first."""

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    # Query uses partial index ix_brief_uploads_draft_id_created_at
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
    return success_response(
        data=[BriefUploadRead.model_validate(u).model_dump() for u in uploads],
        message="Brief uploads retrieved successfully",
    )


@router.get("/{draft_id}/brief-uploads/{upload_id}/download-url")
async def get_download_url(
    draft_id: str,
    upload_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Generate presigned download URL for a brief upload.

    URL is generated on-demand from the storage_key stored in database.
    Expires in 1 hour.
    """
    s3 = get_s3_client()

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
        raise HTTPException(status_code=404, detail="Upload not found")

    download_url = s3.generate_presigned_get_url(upload.storage_key)

    return success_response(
        data={
            "download_url": download_url,
            "expires_in": 3600,
            "filename": upload.original_filename,
        },
        message="Download URL generated successfully",
    )


@router.delete("/{draft_id}/brief-uploads/{upload_id}")
async def soft_delete_upload(
    draft_id: str,
    upload_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
):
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

    return success_response(
        data={"upload_id": str(upload.id)},
        message="Upload deleted successfully",
    )


def _generate_storage_key(draft_id: str, upload_id: str, filename: str) -> str:
    """Generate storage key: drafts/{draft_id}/uploads/{upload_id}/{sanitized_filename}.

    Structure prevents path traversal and keeps files organized by draft.
    """
    import re

    # Sanitize filename: remove path components, non-word chars except . and -
    sanitized = filename.replace("\\", "/").split("/")[-1]
    sanitized = re.sub(r"[^\w.\-]", "_", sanitized)[:255]

    return f"drafts/{draft_id}/uploads/{upload_id}/{sanitized}"
