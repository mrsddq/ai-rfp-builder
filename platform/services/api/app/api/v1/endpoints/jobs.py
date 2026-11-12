"""Job progress tracking via Server-Sent Events (SSE)."""

from __future__ import annotations

import asyncio
import json
import logging
import uuid
from typing import Annotated, AsyncGenerator

from fastapi import APIRouter, Depends, HTTPException
from fastapi.responses import StreamingResponse
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.utils import success_response
from app.db.session import get_db
from app.models.extraction_job import ExtractionJob

logger = logging.getLogger(__name__)

router = APIRouter(prefix="/jobs", tags=["jobs"])


@router.get("/{job_id}/progress")
async def stream_job_progress(
    job_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Stream real-time job progress via Server-Sent Events (SSE).

    Client usage (JavaScript):
    ```
    const eventSource = new EventSource(`/api/v1/jobs/${job_id}/progress`);
    eventSource.onmessage = (event) => {
        const progress = JSON.parse(event.data);
        progressBar.value = progress.progress_pct;
        statusText.textContent = progress.current_stage;

        if (progress.status === 'complete' || progress.status === 'failed') {
            eventSource.close();
        }
    };
    eventSource.onerror = () => {
        console.error("SSE connection failed");
        eventSource.close();
    };
    ```

    Returns:
        Server-Sent Event stream with progress updates
    """

    async def event_generator() -> AsyncGenerator[str, None]:
        """Generate SSE messages with job progress updates."""
        try:
            job = await db.get(ExtractionJob, uuid.UUID(job_id))
            if not job:
                yield f"data: {json.dumps({'error': 'Job not found'})}\n\n"
                return

            # Send initial state
            yield f"data: {json.dumps(job.to_dict())}\n\n"

            # Poll for updates every 500ms until job completes
            poll_count = 0
            max_polls = 7200  # 60 minutes max (500ms * 7200 = 3600s)

            while poll_count < max_polls:
                poll_count += 1

                # Refresh job from DB
                await db.refresh(job)

                # Send current state
                yield f"data: {json.dumps(job.to_dict())}\n\n"

                # If job is done, close the stream
                if job.status in ["complete", "failed"]:
                    logger.info(f"Job {job_id} reached terminal state: {job.status}")
                    break

                # Wait before next poll
                await asyncio.sleep(0.5)

            logger.info(f"SSE stream closed for job {job_id} after {poll_count} polls")

        except Exception as e:
            logger.error(f"Error in SSE stream for job {job_id}: {str(e)}")
            yield f"data: {json.dumps({'error': str(e)})}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "X-Accel-Buffering": "no",
            "Connection": "keep-alive",
        },
    )


@router.get("/{job_id}")
async def get_job_status(
    job_id: str,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Get current job status (one-shot, not streaming).

    Use this for manual status checks instead of SSE streaming.

    Returns:
        Current job state
    """
    job = await db.get(ExtractionJob, uuid.UUID(job_id))
    if not job:
        raise HTTPException(status_code=404, detail="Job not found")

    return success_response(
        data=job.to_dict(),
        message="Job status retrieved successfully",
    )
