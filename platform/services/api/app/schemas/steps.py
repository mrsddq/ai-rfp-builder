from __future__ import annotations

from decimal import Decimal

from pydantic import BaseModel, Field, model_validator

from app.models.enums import GeoScope
from app.schemas.base import StrictModel
from app.schemas.common import ValueInCrore


class Step1Autosave(StrictModel):
    """PATCH body for Step 1. Every field optional by design."""

    brief_text: str | None = None
    procurement_title: str | None = Field(default=None, max_length=500)
    ministry_id: int | None = None
    sector_id: int | None = None
    estimated_value_crore: ValueInCrore | None = None
    platform_id: int | None = None
    geo_scope: GeoScope | None = None
    category_id: int | None = None


class Step1Complete(StrictModel):

    brief_text: str | None = None
    procurement_title: str = Field(min_length=1, max_length=500)
    sector_id: int
    estimated_value_crore: Decimal = Field(gt=0, max_digits=14, decimal_places=2)
    platform_id: int
    geo_scope: GeoScope
    category_id: int

    upload_count: int = Field(default=0, ge=0)

    @model_validator(mode="after")
    def _brief_content_present(self) -> Step1Complete:
        has_text = self.brief_text is not None and self.brief_text.strip() != ""
        if not has_text and self.upload_count < 1:
            raise ValueError(
                "Step 1 requires brief content: either brief_text or at least one uploaded file."
            )
        return self

    @model_validator(mode="after")
    def _estimated_value_is_sane(self) -> Step1Complete:
        if self.estimated_value_crore > Decimal("1000000"):
            raise ValueError("estimated_value_crore looks like a typo (> 10 lakh crore).")
        return self


class Step2Autosave(StrictModel):
    """PATCH body for Step 2."""

    document_type_id: int | None = None
    template_id: int | None = None


class Step2Complete(StrictModel):
    """Both of Step 2's fields are required by the UI."""

    document_type_id: int
    template_id: int


STEP_AUTOSAVE: dict[int, type[BaseModel]] = {
    1: Step1Autosave,
    2: Step2Autosave,
}
"""Keyed by step number so the generic PATCH endpoint stays one code path."""

STEP_COMPLETE: dict[int, type[BaseModel]] = {
    1: Step1Complete,
    2: Step2Complete,
}


def autosave_schema(step: int) -> type[BaseModel] | None:
    """The step's PATCH schema, or None if the step has no directly-editable fields."""
    return STEP_AUTOSAVE.get(step)


def complete_schema(step: int) -> type[BaseModel] | None:
    """The step's advance gate, or None when completeness is a cross-row service check."""
    return STEP_COMPLETE.get(step)
