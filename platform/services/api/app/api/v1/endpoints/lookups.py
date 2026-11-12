"""Read-only endpoint for the wizard's dropdown/lookup data.

Static reference data (ministries, sectors, platforms, categories, document types,
geo scopes) -- fetched once per session, not per-draft. See ``LookupOptionsRead``
docstring for why this is one endpoint rather than six.
"""

from __future__ import annotations

from typing import Annotated

from fastapi import APIRouter, Depends
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.utils import success_response
from app.db.session import get_db
from app.models.enums import GeoScope
from app.models.lookups import Category, DocumentType, Ministry, ProcurementPlatform, Sector
from app.schemas.lookup import LookupOptionsRead, LookupRead

router = APIRouter(prefix="/lookups", tags=["lookups"])


@router.get("")
async def get_lookup_options(
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Everything Steps 1-2's selects need, in one response.

    Only ``is_active`` rows, ordered alphabetically by ``name``. Inactive rows
    (retired ministries, deprecated platforms) stay in the table for FK integrity
    on old drafts but never appear here.
    """

    async def _active_sorted(model):
        result = await db.execute(
            select(model).where(model.is_active.is_(True)).order_by(model.name)
        )
        return result.scalars().all()

    ministries = await _active_sorted(Ministry)
    sectors = await _active_sorted(Sector)
    platforms = await _active_sorted(ProcurementPlatform)
    categories = await _active_sorted(Category)
    document_types = await _active_sorted(DocumentType)

    options = LookupOptionsRead(
        ministries=[LookupRead.model_validate(m) for m in ministries],
        sectors=[LookupRead.model_validate(s) for s in sectors],
        platforms=[LookupRead.model_validate(p) for p in platforms],
        categories=[LookupRead.model_validate(c) for c in categories],
        document_types=[LookupRead.model_validate(d) for d in document_types],
        geo_scopes=[g.value for g in GeoScope],
    )

    return success_response(
        data=options.model_dump(),
        message="Lookup options retrieved successfully",
    )
