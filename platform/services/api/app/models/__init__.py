"""Every model, imported for its registration side effect.

Importing this package is what populates ``Base.metadata``. Alembic's ``env.py`` and
any ``create_all`` must import it, or autogenerate will cheerfully propose dropping
tables it simply never saw.

Order matters only to humans -- SQLAlchemy resolves FKs by string name once all
mappers are configured -- so these are listed in dependency order, to be read as the
schema's shape:

    users -> lookups -> templates / knowledge bases -> drafts
          -> step states, uploads, AI jobs, questions, activity log
          -> reference corpus and per-draft joins (Step 5)
          -> generated documents and sections (Step 6) -> findings (7) -> renders (8)

All eight steps are modelled. Steps 1-2 are columns on ``drafts`` because they are
single-valued per draft; Steps 3-8 are one-to-many and own their tables.
"""

from app.db.base import Base, metadata
from app.models.activity import DraftActivityLog
from app.models.brief_upload import BriefUpload
from app.models.compliance import DraftCompliance
from app.models.draft import Draft
from app.models.extraction_job import ExtractionJob
from app.models.enums import (
    STEP_MAX,
    STEP_MIN,
    STEP_TITLES,
    DraftStatus,
    FindingSeverity,
    FindingStatus,
    GeneratedDocumentStatus,
    GeoScope,
    ReferenceStrength,
    RenderFormat,
    StepStatus,
    UploadValidationStatus,
    UserRole,
)
from app.models.generated_document import (
    DocumentRender,
    GeneratedDocument,
    GeneratedDocumentSection,
)
from app.models.knowledge_base import DraftKnowledgeBase, KnowledgeBase
from app.models.lookups import (
    Category,
    DocumentType,
    Ministry,
    ProcurementPlatform,
    Sector,
)
from app.models.reference import (
    DraftReferenceClause,
    DraftReferenceProcurement,
    PastProcurement,
    ReferenceClause,
)
from app.models.requirement import DraftRequirementQuestion
from app.models.step_state import DraftStepState
from app.models.template import DocumentTemplate, DraftTemplate
from app.models.user import User

__all__ = [
    "Base",
    "metadata",
    # Entities
    "User",
    "Ministry",
    "Sector",
    "ProcurementPlatform",
    "Category",
    "DocumentType",
    "DocumentTemplate",
    "DraftTemplate",
    "KnowledgeBase",
    "Draft",
    "DraftStepState",
    "DraftActivityLog",
    "BriefUpload",
    "ExtractionJob",
    "DraftCompliance",
    "DraftKnowledgeBase",
    "DraftRequirementQuestion",
    "PastProcurement",
    "ReferenceClause",
    "DraftReferenceProcurement",
    "DraftReferenceClause",
    "GeneratedDocument",
    "GeneratedDocumentSection",
    "ComplianceFinding",
    "DocumentRender",
    # Enums and constants
    "DraftStatus",
    "FindingSeverity",
    "FindingStatus",
    "GeneratedDocumentStatus",
    "ReferenceStrength",
    "RenderFormat",
    "GeoScope",
    "StepStatus",
    "UploadValidationStatus",
    "UserRole",
    "STEP_MIN",
    "STEP_MAX",
    "STEP_TITLES",
]
