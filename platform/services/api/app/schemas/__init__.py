"""Public schema surface.

The stale pre-trim version of this file imported ``Page``, ``ErrorDetail``, a
``schemas/steps/`` package, and ``schemas/extraction`` -- none of which exist -- so
importing anything under ``app.schemas`` failed on this module. Rebuilt to match what
is on disk.
"""

from app.schemas.base import ORMModel, StrictModel
from app.schemas.brief_upload import BriefUploadRead
from app.schemas.common import Confidence, Percentage, ValueInCrore
from app.schemas.compliance import (
    ComplianceFindingRead,
    ComplianceReportRead,
    FindingResolve,
)
from app.schemas.draft import (
    ActivityLogRead,
    DraftCreate,
    DraftProgressRead,
    DraftRead,
    DraftStatusUpdate,
    DraftSummaryRead,
    StepAdvance,
    StepStateRead,
)
from app.schemas.generated_document import (
    DocumentRenderRead,
    GeneratedDocumentRead,
    RenderRequest,
    SectionRead,
    SectionUpdate,
)
from app.schemas.knowledge_base import (
    KnowledgeBaseMatchRead,
    KnowledgeBaseRead,
    KnowledgeBaseSelection,
)
from app.schemas.lookup import (
    DocumentTemplateRead,
    DraftTemplateRead,
    LookupOptionsRead,
    LookupRead,
    TemplateChoicesRead,
)
from app.schemas.reference import (
    PastProcurementRead,
    ReferenceClauseMatchRead,
    ReferenceClauseRead,
    ReferenceProcurementMatchRead,
    ReferenceSelection,
)
from app.schemas.requirement import (
    RequirementAnswer,
    RequirementProgressRead,
    RequirementQuestionRead,
)
from app.schemas.steps import (
    STEP_AUTOSAVE,
    STEP_COMPLETE,
    Step1Autosave,
    Step1Complete,
    Step2Autosave,
    Step2Complete,
    autosave_schema,
    complete_schema,
)
from app.schemas.user import UserCreate, UserRead, UserSummary

__all__ = [
    # Bases and scalars
    "ORMModel",
    "StrictModel",
    "ValueInCrore",
    "Confidence",
    "Percentage",
    # Users and lookups
    "UserCreate",
    "UserRead",
    "UserSummary",
    "LookupRead",
    "LookupOptionsRead",
    "DocumentTemplateRead",
    "DraftTemplateRead",
    "TemplateChoicesRead",
    # Draft shell and progress
    "DraftCreate",
    "DraftRead",
    "DraftSummaryRead",
    "DraftProgressRead",
    "DraftStatusUpdate",
    "StepAdvance",
    "StepStateRead",
    "ActivityLogRead",
    # Step 1
    "BriefUploadRead",
    # Step 3
    "KnowledgeBaseRead",
    "KnowledgeBaseMatchRead",
    "KnowledgeBaseSelection",
    # Step 4
    "RequirementQuestionRead",
    "RequirementProgressRead",
    "RequirementAnswer",
    # Step 5
    "PastProcurementRead",
    "ReferenceProcurementMatchRead",
    "ReferenceClauseRead",
    "ReferenceClauseMatchRead",
    "ReferenceSelection",
    # Steps 6 and 8
    "GeneratedDocumentRead",
    "SectionRead",
    "SectionUpdate",
    "DocumentRenderRead",
    "RenderRequest",
    # Step 7
    "ComplianceFindingRead",
    "ComplianceReportRead",
    "FindingResolve",
    # The autosave / complete split
    "STEP_AUTOSAVE",
    "STEP_COMPLETE",
    "Step1Autosave",
    "Step1Complete",
    "Step2Autosave",
    "Step2Complete",
    "autosave_schema",
    "complete_schema",
]
