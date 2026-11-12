"""API router aggregation."""

from fastapi import APIRouter

from app.api.v1.endpoints.brief_uploads import router as brief_uploads_router
from app.api.v1.endpoints.drafts import router as drafts_router
from app.api.v1.endpoints.jobs import router as jobs_router
from app.api.v1.endpoints.lookups import router as lookups_router

api_router = APIRouter(prefix="/api/v1")
api_router.include_router(drafts_router)
api_router.include_router(brief_uploads_router)
api_router.include_router(jobs_router)
api_router.include_router(lookups_router)

__all__ = ["api_router"]
