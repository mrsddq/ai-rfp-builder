"""Celery tasks for extraction and AI validation."""

from __future__ import annotations

import asyncio
import logging
import uuid
from typing import Any

from app.db.session import SessionLocal
from app.models.extraction_job import ExtractionJob
from app.services.ai_client import get_ai_suggestions, validate_field_suggestion
from app.services.celery_app import celery_app
from app.services.extraction_client import get_extraction_client

logger = logging.getLogger(__name__)


@celery_app.task(
    name="extract_brief_files",
    bind=True,
    autoretry_for=(Exception,),
    retry_kwargs={"max_retries": 2},
    retry_backoff=True,
)
def extract_brief_files(
    self: Any,
    job_id: str,
    storage_keys: list[str],
    draft_id: str,
) -> dict[str, Any]:
    """Orchestrate extraction and AI validation for a batch of files.

    Celery task that:
    1. If storage_keys is non-empty: updates job status to 'extracting',
       calls extraction service (sync, blocks until done), stores the result
    2. Calls the AI suggestion service (sync) with brief_text + extraction
       result merged into one payload -- runs even if there are no files
    3. Validates AI-suggested fields against DB lookups
    4. Updates job with final ai_response (raw) and ai_suggestions (matched)

    Args:
        job_id: ExtractionJob UUID
        storage_keys: List of S3 storage keys to extract (may be empty)
        draft_id: Draft UUID (for context)

    Returns:
        Final job state dict
    """
    # Use sync context to run async operations
    loop = asyncio.new_event_loop()
    asyncio.set_event_loop(loop)
    try:
        return loop.run_until_complete(
            _extract_and_validate(job_id, storage_keys, draft_id)
        )
    finally:
        loop.close()


async def _extract_and_validate(
    job_id: str,
    storage_keys: list[str],
    draft_id: str,
) -> dict[str, Any]:
    """Async extraction and validation logic.

    Args:
        job_id: ExtractionJob UUID
        storage_keys: List of S3 storage keys (may be empty -- extraction is
            skipped in that case, but the AI suggestion call still runs)
        draft_id: Draft UUID

    Returns:
        Final job state
    """
    async with SessionLocal() as db:
        job = await db.get(ExtractionJob, uuid.UUID(job_id))
        if not job:
            logger.error(f"ExtractionJob {job_id} not found")
            raise ValueError(f"Job {job_id} not found")

        # Fetch brief_text from the draft
        from app.models import Draft
        draft = await db.get(Draft, uuid.UUID(draft_id))
        if not draft:
            logger.error(f"Draft {draft_id} not found")
            raise ValueError(f"Draft {draft_id} not found")
        brief_text = draft.brief_text

        try:
            extraction_result: dict[str, Any] | None = None

            if storage_keys:
                # Stage 1: Extraction (only when there are valid files)
                logger.info(f"Starting extraction for job {job_id}")
                job.status = "extracting"
                job.current_stage = "Extracting text from documents..."
                job.progress_pct = 25
                await db.commit()

                extraction_result = await get_extraction_client().extract_brief_files(
                    uuid.UUID(draft_id), storage_keys
                )

                job.extraction_result = extraction_result
                await db.commit()
                logger.info(f"Extraction complete for job {job_id}")
            else:
                logger.info(f"No files for job {job_id}; skipping extraction stage")

            # Stage 2: AI suggestion call -- always runs. brief_text and/or
            # the extraction result feed it as one merged payload.
            logger.info(f"Starting AI suggestion call for job {job_id}")
            job.status = "validating"
            job.current_stage = "Getting AI suggestions..."
            job.progress_pct = 60
            await db.commit()

            ai_request_payload = {
                "brief_text": brief_text or "",
                "documents": (extraction_result or {}).get("documents", []),
                "total_files": (extraction_result or {}).get("total_files", 0),
                "successful_extractions": (extraction_result or {}).get(
                    "successful_extractions", 0
                ),
                "processing_time_seconds": (extraction_result or {}).get(
                    "processing_time_seconds", 0
                ),
            }

            ai_response = await get_ai_suggestions(ai_request_payload)
            job.ai_response = ai_response
            await db.commit()

            ai_suggestions = {}

            for field_name, field_data in ai_response.get("fields", {}).items():
                suggested_value = field_data.get("value")
                original_confidence = field_data.get("confidence", 1.0)

                if not suggested_value:
                    ai_suggestions[field_name] = None
                    continue

                validated = await validate_field_suggestion(
                    field_name, suggested_value, db
                )

                if validated:
                    ai_suggestions[field_name] = {
                        **validated,
                        "original_confidence": original_confidence,
                    }
                else:
                    ai_suggestions[field_name] = None

            job.ai_suggestions = ai_suggestions
            job.status = "complete"
            job.current_stage = "Complete"
            job.progress_pct = 100
            await db.commit()

            logger.info(
                f"AI validation complete for job {job_id}: "
                f"{sum(1 for v in ai_suggestions.values() if v is not None)}/{len(ai_suggestions)} fields matched"
            )

            return job.to_dict()

        except Exception as e:
            logger.error(f"Error processing job {job_id}: {str(e)}", exc_info=True)
            job.status = "failed"
            job.error_message = str(e)
            await db.commit()
            raise
