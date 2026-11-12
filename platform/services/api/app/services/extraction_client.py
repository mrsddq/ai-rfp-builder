"""HTTP client for external extraction service."""

from __future__ import annotations

import logging
import uuid
from typing import Any

import httpx

from app.core.config import get_settings
from app.services.s3_client import get_s3_client

logger = logging.getLogger(__name__)


class ExtractionClient:
    """Calls external extraction service endpoints."""

    def __init__(self):
        self.settings = get_settings()

    async def extract_brief_files(
        self, draft_id: uuid.UUID, storage_keys: list[str]
    ) -> dict[str, Any]:
        """Submit brief files for extraction and block until the result comes back.

        No webhook_url, no job_id/status_url handshake -- this is a plain
        request/response call. The extraction service is expected to do the work
        inline and return the full result in this response.

        NOTE: assumes the same ``/api/v1/extract`` endpoint returns full results
        synchronously when no ``webhook_url`` is supplied. If the extraction
        service actually exposes a separate sync-mode path, update ``url`` below.

        Args:
            draft_id: The draft being processed
            storage_keys: S3 storage keys of files to extract

        Returns:
            The extraction result payload (documents, text, metadata, etc.)
        """
        url = f"{self.settings.extraction_service_url}/api/v1/extract"
        s3 = get_s3_client()

        # Download files from S3 and prepare multipart upload
        files_data = []
        for storage_key in storage_keys:
            try:
                obj_response = s3.client.get_object(
                    Bucket=self.settings.s3_bucket_name, Key=storage_key
                )
                full_content = obj_response["Body"].read()

                filename = storage_key.split("/")[-1]
                files_data.append(("files", (filename, full_content)))
            except Exception as e:
                logger.error(f"Failed to download {storage_key} from S3: {e}")
                raise

        # This call blocks for as long as the extraction service takes to
        # process every file -- there is no webhook, no job_id, nothing async
        # about it from here on. The caller's own request stays open the whole
        # time.
        async with httpx.AsyncClient(timeout=self.settings.extraction_service_timeout) as client:
            response = await client.post(url, files=files_data)
            response.raise_for_status()
            result = response.json()
            logger.info(f"Extraction completed synchronously for draft {draft_id}")
            return result

    async def health_check(self) -> bool:
        """Check if extraction service is available."""
        try:
            url = f"{self.settings.extraction_service_url}/health"
            async with httpx.AsyncClient(timeout=5) as client:
                response = await client.get(url)
            return response.status_code == 200
        except Exception as e:
            logger.warning(f"Extraction service health check failed: {e}")
            return False


def get_extraction_client() -> ExtractionClient:
    """Get extraction service client."""
    return ExtractionClient()
