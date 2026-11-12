"""Extraction service webhook result schema."""

from __future__ import annotations

from datetime import datetime
from typing import Any

from pydantic import BaseModel


class DocumentContent(BaseModel):
    """Individual content block from extracted document."""

    block_id: int
    type: str  # "text", "table", "image", etc.
    text: str | None = None  # Some blocks (images, tables) may not have text
    page: int | None = None


class DocumentMetadata(BaseModel):
    """Document metadata from extraction."""

    document_type: str | None = None
    keywords: list[str] = []
    summary: str | None = None
    critical_sections: list[str] = []
    organization: str | None = None
    timeline: dict[str, Any] = {}
    evaluation_criteria: list[str] = []
    submission_requirements: list[str] = []


class ExtractedDocument(BaseModel):
    """One extracted document from the batch."""

    file_name: str
    content: list[DocumentContent]
    clean_text: str
    sections: list[str]
    tables_markdown: list[str] = []
    tables_html: list[str] = []
    num_pages: int
    num_images_detected: int = 0
    num_tables_detected: int = 0
    is_scanned: bool
    extraction_method: str
    extraction_quality: str  # "full", "partial", "degraded"
    warnings: list[str] = []
    metadata: DocumentMetadata


class ExtractionResult(BaseModel):
    """Extraction results for all documents in a job."""

    documents: list[ExtractedDocument]
    total_files: int
    successful_extractions: int
    processing_time_seconds: float


class JobResultResponse(BaseModel):
    """Complete webhook payload from extraction service."""

    job_id: str
    status: str  # "completed" or "failed"
    result: ExtractionResult | None = None
    error: str | None = None
    created_at: float
    completed_at: float
