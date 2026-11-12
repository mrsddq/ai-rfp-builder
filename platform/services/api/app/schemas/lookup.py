"""Read models for the wizard's dropdowns and catalogues."""

from __future__ import annotations

from app.schemas.base import ORMModel


class LookupRead(ORMModel):
    id: int
    code: str
    name: str


class LookupOptionsRead(ORMModel):
    """Everything Steps 1-2's selects need to render, in one response.

    One endpoint rather than six: these are tens of rows in total and the form cannot
    render usefully until all of them have arrived, so six round trips would only add
    latency and six loading states.
    """

    ministries: list[LookupRead]
    sectors: list[LookupRead]
    platforms: list[LookupRead]
    categories: list[LookupRead]
    document_types: list[LookupRead]
    geo_scopes: list[str]


class DocumentTemplateRead(LookupRead):
    """One card in Step 2's template picker."""

    document_type_id: int | None = None
    authority: str | None = None
    description: str | None = None
    version: str | None = None
    is_builtin: bool = True


class TemplateChoicesRead(ORMModel):
    """The picker plus the AI's proposal, which is what drives the badge.

    ``recommended_template_id`` is sent alongside the list rather than as a flag on
    each row, so the front end cannot render two Recommended badges.
    """

    templates: list[DocumentTemplateRead]
    recommended_template_id: int | None = None
    recommendation_rationale: str | None = None


class DraftTemplateRead(ORMModel):
    """The single template chosen for a draft."""

    template_id: int
    template: DocumentTemplateRead | None = None
    was_recommended: bool = False
