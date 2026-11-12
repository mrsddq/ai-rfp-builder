"""AI service client for field extraction and suggestion."""

from __future__ import annotations

import asyncio
import logging
import re
from decimal import Decimal
from typing import Any

from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.models.enums import GeoScope
from app.models.lookups import Category, DocumentType, Ministry, ProcurementPlatform, Sector

logger = logging.getLogger(__name__)

# No real AI service exists yet. get_ai_suggestions() simulates one until a
# URL is available -- swap the body for a real httpx.AsyncClient POST to
# settings.ai_service_url (see ExtractionClient.extract_brief_files for the
# pattern to follow) once the service is ready.
MOCK_AI_RESPONSE_DELAY_SECONDS = 5


async def get_ai_suggestions(payload: dict[str, Any]) -> dict[str, Any]:
    """Get field suggestions from the AI service.

    Currently mocked: simulates the real service's latency and returns a
    static response, ignoring `payload`. In production, this would POST
    `payload` (brief_text + extraction result, merged -- see
    app/services/celery_tasks.py) to the real AI service and return its
    response as-is.

    Args:
        payload: {"brief_text": str, "documents": [...], "total_files": int,
                  "successful_extractions": int, "processing_time_seconds": float}

    Returns:
        Dict with 'fields' and 'processing_time_seconds'
    """
    logger.info("Calling AI service (mocked, simulated %ss delay)", MOCK_AI_RESPONSE_DELAY_SECONDS)
    await asyncio.sleep(MOCK_AI_RESPONSE_DELAY_SECONDS)

    return {
        "fields": {
            "procurement_title": {
                "value": "Engagement of an implementation agency for design, development and operations of an AI-based RFP Authoring (Tender Generation) Platform",
                "confidence": 1,
            },
            "ministry_department": {
                "value": "Ministry of Electronics and Information Technology (MeitY), National e-Governance Division (NeGD)",
                "confidence": 1,
            },
            "sector": {
                "value": "Information Technology / e-Governance",
                "confidence": 1,
            },
            "estimated_value": {
                "value": "Rs. 4.80 crore",
                "confidence": 1,
            },
            "procurement_platform": {
                "value": "CPPP (eProcure)",
                "confidence": 1,
            },
            "geographical_scope": {
                "value": "Central (Government of India), pan-India user base",
                "confidence": 1,
            },
            "document_type": {
                "value": "RFP",
                "confidence": 0.9,
            },
            "category": {
                "value": "Services",
                "confidence": 1,
            },
        },
        "processing_time_seconds": 4.813,
    }


async def validate_field_suggestion(
    field_name: str, suggested_value: str, db: AsyncSession
) -> dict[str, Any] | None:
    """Validate and match a suggested field value against DB lookups.

    If the field matches a lookup table, returns the matched record info.
    If the field is free-text (procurement_title, estimated_value), returns
    the parsed/validated value.
    If no match found, returns None.

    Args:
        field_name: One of: procurement_title, ministry_department, sector,
                    category, procurement_platform, geographical_scope,
                    estimated_value, document_type
        suggested_value: The raw suggested value from AI service
        db: AsyncSession for DB queries

    Returns:
        Dict with matched info (id, value, name, code, confidence) or None
    """
    if not suggested_value or not suggested_value.strip():
        return None

    try:
        if field_name == "procurement_title":
            # Free text -- just validate length and return as-is
            if len(suggested_value) > 500:
                return None
            return {
                "original_value": suggested_value,
                "matched_value": suggested_value,
                "confidence": 1.0,
            }

        elif field_name == "ministry_department":
            # Lookup by name or code in ministries table
            return await _lookup_by_name_or_code(
                Ministry, suggested_value, db, "ministry"
            )

        elif field_name == "sector":
            # Lookup by name or code in sectors table
            return await _lookup_by_name_or_code(Sector, suggested_value, db, "sector")

        elif field_name == "category":
            # Lookup by name or code in categories table
            return await _lookup_by_name_or_code(Category, suggested_value, db, "category")

        elif field_name == "procurement_platform":
            # Lookup by name or code in procurement_platforms table
            return await _lookup_by_name_or_code(
                ProcurementPlatform, suggested_value, db, "platform"
            )

        elif field_name == "geographical_scope":
            # Map to GeoScope enum (CENTER or STATE)
            return _validate_geo_scope(suggested_value)

        elif field_name == "estimated_value":
            # Parse "Rs. X.XX crore" format
            return _parse_estimated_value(suggested_value)

        elif field_name == "document_type":
            # Lookup by name or code in document_types table
            return await _lookup_by_name_or_code(
                DocumentType, suggested_value, db, "document_type"
            )

        else:
            logger.warning(f"Unknown field name for validation: {field_name}")
            return None

    except Exception as e:
        logger.error(f"Error validating field {field_name}: {e}")
        return None


async def _lookup_by_name_or_code(
    model_class: type, suggested_value: str, db: AsyncSession, field_type: str
) -> dict[str, Any] | None:
    """Generic lookup: find a record by name or code, fuzzy match if needed.

    First tries exact match on name, then on code (case-insensitive).
    If no exact match, does simple substring match.

    Args:
        model_class: SQLAlchemy model (Ministry, Sector, etc.)
        suggested_value: The value to search for
        db: AsyncSession
        field_type: Label for the response (ministry, sector, platform, etc.)

    Returns:
        Dict with matched record info or None
    """
    suggested_lower = suggested_value.lower().strip()

    # Try exact match on name (case-insensitive)
    result = await db.execute(
        select(model_class)
        .where(
            (model_class.name.ilike(suggested_value))
            & (model_class.is_active.is_(True))
        )
        .limit(1)
    )
    record = result.scalar_one_or_none()

    if record:
        return {
            "original_value": suggested_value,
            "matched_value": record.name,
            "matched_id": record.id,
            "matched_code": record.code,
            "field_type": field_type,
            "confidence": 1.0,
        }

    # Try exact match on code (case-insensitive)
    result = await db.execute(
        select(model_class)
        .where(
            (model_class.code.ilike(suggested_value))
            & (model_class.is_active.is_(True))
        )
        .limit(1)
    )
    record = result.scalar_one_or_none()

    if record:
        return {
            "original_value": suggested_value,
            "matched_value": record.name,
            "matched_id": record.id,
            "matched_code": record.code,
            "field_type": field_type,
            "confidence": 1.0,
        }

    # Try substring match in name (case-insensitive)
    result = await db.execute(
        select(model_class)
        .where(
            (model_class.name.ilike(f"%{suggested_lower}%"))
            & (model_class.is_active.is_(True))
        )
        .limit(1)
    )
    record = result.scalar_one_or_none()

    if record:
        # Lower confidence for substring match
        return {
            "original_value": suggested_value,
            "matched_value": record.name,
            "matched_id": record.id,
            "matched_code": record.code,
            "field_type": field_type,
            "confidence": 0.7,  # Fuzzy match
        }

    logger.debug(f"No match found for {field_type}: {suggested_value}")
    return None


def _validate_geo_scope(suggested_value: str) -> dict[str, Any] | None:
    """Map suggested geographical scope to CENTER or STATE.

    Args:
        suggested_value: Raw text from AI service

    Returns:
        Dict with mapped value or None
    """
    suggested_lower = suggested_value.lower()

    # Keywords for CENTER (national/all-India)
    center_keywords = [
        "central",
        "government of india",
        "goi",
        "national",
        "pan-india",
        "all india",
        "india",
    ]

    # Keywords for STATE (state-level)
    state_keywords = ["state", "provincial"]

    if any(kw in suggested_lower for kw in center_keywords):
        return {
            "original_value": suggested_value,
            "matched_value": "center",
            "confidence": 1.0,
        }

    if any(kw in suggested_lower for kw in state_keywords):
        return {
            "original_value": suggested_value,
            "matched_value": "state",
            "confidence": 1.0,
        }

    logger.debug(f"Could not map geographical scope: {suggested_value}")
    return None


def _parse_estimated_value(suggested_value: str) -> dict[str, Any] | None:
    """Parse estimated value from text like 'Rs. 4.80 crore'.

    Extracts the numeric part and returns as Decimal in crores.

    Args:
        suggested_value: Raw text value

    Returns:
        Dict with parsed value or None
    """
    try:
        # Extract numbers (including decimals) from the string
        # Pattern: optional "Rs.", then digits with optional decimal point
        match = re.search(r"(\d+(?:\.\d+)?)\s*(?:crore|cr|lakh|lacs)?", suggested_value, re.IGNORECASE)

        if not match:
            return None

        value_str = match.group(1)
        value = Decimal(value_str)

        # Basic sanity check: value should be > 0 and < 1 million crore
        if value <= 0 or value > Decimal("1000000"):
            return None

        return {
            "original_value": suggested_value,
            "matched_value": float(value),
            "confidence": 0.9,  # Slightly lower than lookup matches
        }

    except Exception as e:
        logger.debug(f"Failed to parse estimated value '{suggested_value}': {e}")
        return None
