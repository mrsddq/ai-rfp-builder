
from __future__ import annotations

from enum import StrEnum

import sqlalchemy as sa


class DraftStatus(StrEnum):
    """Lifecycle of a draft. Expected to grow (published, cancelled, awarded)."""

    DRAFT = "draft"
    IN_REVIEW = "in_review"
    FINALIZED = "finalized"
    ARCHIVED = "archived"


class StepStatus(StrEnum):

    NOT_STARTED = "not_started"
    IN_PROGRESS = "in_progress"
    COMPLETED = "completed"


class UserRole(StrEnum):
    ADMIN = "admin"


class UploadValidationStatus(StrEnum):
    PENDING = "pending"
    VALID = "valid"
    INVALID = "invalid"


class SuggestionStatus(StrEnum):
    PROPOSED = "proposed"
    ACCEPTED = "accepted"
    EDITED = "edited"
    REJECTED = "rejected"
    SUPERSEDED = "superseded"


class ReferenceStrength(StrEnum):
    """How strongly a past clause is recommended for reuse (Step 5).

    Coarse buckets rather than a score because that is what the UI renders -- a badge,
    not a number. The underlying model score, if there is one, lives on the join's
    ``relevance_pct``.
    """

    STRONG = "strong"
    MODERATE = "moderate"
    WEAK = "weak"


class GeneratedDocumentStatus(StrEnum):
    """Lifecycle of one generated draft document (Step 6)."""

    GENERATING = "generating"
    READY = "ready"
    FAILED = "failed"
    SUPERSEDED = "superseded"
    """Set when a newer version is generated. Old versions are kept, not deleted --
    the user may have edited sections in one, and regeneration must not silently
    discard their work.
    """


class FindingSeverity(StrEnum):
    """Step 7's severity buckets, matching the stat cards on the screen."""

    CRITICAL = "critical"
    WARNING = "warning"
    INFO = "info"


class FindingStatus(StrEnum):
    """What the user did about a compliance finding.

    ``ignored`` is distinct from ``accepted``: accepting means the recommended fix was
    applied, ignoring means the user overrode the check. Only the latter demands a
    written justification -- see the CHECK in ``models/compliance.py``.
    """

    OPEN = "open"
    ACCEPTED = "accepted"
    IGNORED = "ignored"


class RenderFormat(StrEnum):
    """Step 8's download formats. Will grow (ODT is plausible for government use)."""

    PDF = "pdf"
    DOCX = "docx"


class GeoScope(StrEnum):
    """The one native PG enum. Fixed by law; will not grow."""

    CENTER = "center"
    STATE = "state"


class EvaluationMethod(StrEnum):
    """How bids are evaluated for the draft's chosen template (Step 2)
    """

    QCBS = "qcbs"
    FBS = "fbs"
    LCS = "lcs"
    CQS = "cqs"
    OPEN = "open"
    LIMITED = "limited"


class SuggestableField(StrEnum):
    """Draft fields the extraction service may propose values for.
    """

    BRIEF_TEXT = "brief_text"
    PROCUREMENT_TITLE = "procurement_title"
    MINISTRY_ID = "ministry_id"
    SECTOR_ID = "sector_id"
    ESTIMATED_VALUE_CRORE = "estimated_value_crore"
    PLATFORM_ID = "platform_id"
    GEO_SCOPE = "geo_scope"
    CATEGORY_ID = "category_id"
    DOCUMENT_TYPE_ID = "document_type_id"


def check_enum(py_enum: type[StrEnum], *, length: int = 32) -> sa.Enum:
    """VARCHAR(length) + CHECK constraint, storing enum *values*.

    ``values_callable`` is the most-forgotten gotcha in SQLAlchemy enum mapping.
    Without it SQLAlchemy persists member *names* (``IN_REVIEW``) instead of values
    (``in_review``), so your Python StrEnum, your JSON API, and your database all
    disagree about what is stored. Set it on every enum column.
    """
    return sa.Enum(
        py_enum,
        native_enum=False,
        create_constraint=True,
        length=length,
        validate_strings=True,
        values_callable=lambda e: [m.value for m in e],
        name=f"{py_enum.__name__.lower()}",
    )


GEO_SCOPE_PG = sa.Enum(
    GeoScope,
    name="geo_scope",
    native_enum=True,
    create_type=True,
    values_callable=lambda e: [m.value for m in e],
)

# Steps are a fixed 8-stage wizard.
STEP_MIN = 1
STEP_MAX = 8

STEP_TITLES: dict[int, str] = {
    1: "Brief",
    2: "Document & Template",
    3: "Knowledge Base",
    4: "Requirements",
    5: "References",
    6: "Draft",
    7: "Compliance",
    8: "Finalize",
}

# Step 7 is where the final processing happens; Step 8 only delivers the result. This
# is why the tender reference is minted on Step 7 completion and is NULL for the whole
# wizard before it -- see ``drafts.tender_reference``.
PROCESSING_STEP = 7
DELIVERY_STEP = 8
