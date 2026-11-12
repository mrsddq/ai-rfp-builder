"""Admin-editable reference data backing the wizard's dropdowns.

These are tables rather than Python enums so that a new ministry, sector, platform,
category, or document type can be added by an administrator without a code deploy
and a migration.

``document_templates`` used to live here. It moved to ``models/template.py`` once
Step 2's screen showed it is not a plain lookup: a template has a document type, an
issuing authority, and -- for user-uploaded ones -- an uploader and a storage key.
"""

from __future__ import annotations

from app.db.base import Base, LookupMixin, TimestampMixin


class Ministry(LookupMixin, TimestampMixin, Base):
    """Ministry / Department. The one Step 1 field not required by the UI."""

    __tablename__ = "ministries"


class Sector(LookupMixin, TimestampMixin, Base):
    """The domain of the procurement: Healthcare, Railways, Defence...

    Distinct from ``Category``, which is the *nature* of what is being bought. The
    Steps 2-4 sidebar labels the sector value under a "Category" heading; that label
    is wrong, not a third dimension.
    """

    __tablename__ = "sectors"


class ProcurementPlatform(LookupMixin, TimestampMixin, Base):
    """e.g. GeM, CPPP, state portals."""

    __tablename__ = "procurement_platforms"


class Category(LookupMixin, TimestampMixin, Base):
    """What is being bought: Goods, Works, Services, Goods & Services."""

    __tablename__ = "categories"


class DocumentType(LookupMixin, TimestampMixin, Base):
    """Step 2's ``Document Type *`` select: RFP, RFQ, EOI, Tender Notice...

    A lookup rather than an enum for the same reason as the others, and because it is
    the primary axis ``document_templates`` and the Step 3 knowledge-base match are
    filtered on -- both want a real FK, not a string.
    """

    __tablename__ = "document_types"
