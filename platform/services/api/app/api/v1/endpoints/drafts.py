"""Draft endpoints."""

from __future__ import annotations

import uuid
from datetime import datetime, timezone
from typing import Annotated

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import select
from sqlalchemy.ext.asyncio import AsyncSession

from app.core.utils import success_response
from app.db.session import get_db
from app.models import Draft, DraftStepState
from app.models.enums import StepStatus
from app.schemas import DraftCreate, DraftRead, Step1Autosave, Step1Complete

router = APIRouter(prefix="/drafts", tags=["drafts"])


@router.post("")
async def create_draft(
    payload: DraftCreate,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Create a new draft and initialize all 8 step states."""

    draft = Draft(
        id=uuid.uuid4(),
        created_by_id=payload.created_by_id,
        current_step=1,
    )
    db.add(draft)
    await db.flush()

    for step in range(1, 9):
        step_state = DraftStepState(draft_id=draft.id, step=step)
        db.add(step_state)

    await db.commit()
    await db.refresh(draft)

    return success_response(
        data=DraftRead.model_validate(draft).model_dump(),
        message="Draft created successfully",
        status_code=201,
    )


@router.patch("/{draft_id}/steps/1/autosave")
async def autosave_step_1(
    draft_id: str,
    payload: Step1Autosave,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Autosave Step 1 data without marking complete. Every field is optional."""

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    if payload.brief_text is not None:
        draft.brief_text = payload.brief_text
    if payload.procurement_title is not None:
        draft.procurement_title = payload.procurement_title
    if payload.sector_id is not None:
        draft.sector_id = payload.sector_id
    if payload.estimated_value_crore is not None:
        draft.estimated_value_crore = payload.estimated_value_crore
    if payload.platform_id is not None:
        draft.platform_id = payload.platform_id
    if payload.geo_scope is not None:
        draft.geo_scope = payload.geo_scope
    if payload.category_id is not None:
        draft.category_id = payload.category_id

    draft.last_autosaved_at = datetime.now(timezone.utc)

    result = await db.execute(
        select(DraftStepState).where(
            (DraftStepState.draft_id == draft_id) & (DraftStepState.step == 1)
        )
    )
    step_state = result.scalar_one_or_none()
    if step_state:
        step_state.status = StepStatus.IN_PROGRESS
        step_state.last_autosaved_at = datetime.now(timezone.utc)

    await db.commit()
    await db.refresh(draft)

    return success_response(
        data=DraftRead.model_validate(draft).model_dump(),
        message="Draft autosaved successfully",
    )


@router.post("/{draft_id}/steps/1/complete")
async def complete_step_1(
    draft_id: str,
    payload: Step1Complete,
    db: Annotated[AsyncSession, Depends(get_db)],
):
    """Complete Step 1: validate all required fields and advance to Step 2.

    The Step1Complete schema enforces:
    - All required fields are non-null
    - brief_text is present, OR at least one file was uploaded (upload_count >= 1)
    - estimated_value_crore is positive and sane
    """

    result = await db.execute(select(Draft).where(Draft.id == draft_id))
    draft = result.scalar_one_or_none()
    if not draft:
        raise HTTPException(status_code=404, detail="Draft not found")

    draft.brief_text = payload.brief_text
    draft.procurement_title = payload.procurement_title
    draft.sector_id = payload.sector_id
    draft.estimated_value_crore = payload.estimated_value_crore
    draft.platform_id = payload.platform_id
    draft.geo_scope = payload.geo_scope
    draft.category_id = payload.category_id
    draft.last_autosaved_at = datetime.now(timezone.utc)

    result = await db.execute(
        select(DraftStepState).where(
            (DraftStepState.draft_id == draft_id) & (DraftStepState.step == 1)
        )
    )
    step_state = result.scalar_one_or_none()
    if step_state:
        step_state.status = StepStatus.COMPLETED
        step_state.completed_at = datetime.now(timezone.utc)
        step_state.last_autosaved_at = datetime.now(timezone.utc)

    draft.current_step = 2

    await db.commit()
    await db.refresh(draft)

    return success_response(
        data=DraftRead.model_validate(draft).model_dump(),
        message="Step 1 completed successfully",
    )
