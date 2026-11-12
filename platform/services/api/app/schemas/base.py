"""Shared Pydantic v2 base configs."""

from __future__ import annotations

from pydantic import BaseModel, ConfigDict


class ORMModel(BaseModel):
    """Read model: constructed from SQLAlchemy instances."""

    model_config = ConfigDict(from_attributes=True)


class StrictModel(BaseModel):
    """Write model: rejects unknown keys.

    ``extra="forbid"`` matters most for autosave. A front-end typo like
    ``procurment_title`` would otherwise be silently accepted and dropped, and the
    user would watch their value vanish on reload with no error anywhere.
    """

    model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)
