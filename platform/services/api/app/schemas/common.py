"""Constrained scalar types shared across schemas.

Annotated aliases rather than repeated ``Field(...)`` calls, so a rule lives in one
place and every schema that uses the value inherits it.
"""

from __future__ import annotations

from decimal import Decimal
from typing import Annotated

from pydantic import Field

ValueInCrore = Annotated[Decimal, Field(ge=0, max_digits=14, decimal_places=2)]
"""Mirrors ``NUMERIC(14, 2)`` and the non-negative CHECK on
``drafts.estimated_value_crore``. Decimal, never float: this is money, and it appears
in a contract.
"""

Confidence = Annotated[Decimal, Field(ge=0, le=1, max_digits=5, decimal_places=4)]
"""A 0..1 model score. Mirrors ``NUMERIC(5, 4)`` plus the unit-range CHECK."""

Percentage = Annotated[Decimal, Field(ge=0, le=100, max_digits=5, decimal_places=2)]
"""Step 3's "95% relevant" and Step 5's relevance scores, which the UI shows as a
percentage rather than a fraction. Kept distinct from ``Confidence`` so the two are
never silently interchanged -- 0.95 and 95 are both valid and mean the same thing in
different units.
"""
