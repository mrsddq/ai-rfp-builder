"""User read/write models."""

from __future__ import annotations

import uuid
from datetime import datetime

from pydantic import EmailStr, Field

from app.models.enums import UserRole
from app.schemas.base import ORMModel, StrictModel


class UserCreate(StrictModel):
    email: EmailStr
    full_name: str | None = Field(default=None, max_length=255)
    role: UserRole = UserRole.ADMIN


class UserSummary(ORMModel):

    id: uuid.UUID
    full_name: str | None
    email: EmailStr


class UserRead(UserSummary):
    role: UserRole
    is_active: bool
    created_at: datetime
