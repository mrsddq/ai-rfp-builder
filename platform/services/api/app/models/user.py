"""User model -- intentionally minimal.

Enough to own a draft and attribute an action. When a real auth provider lands, add
its subject id as a nullable unique column here; the ``drafts.created_by_id`` FK
stays valid either way.
"""

from __future__ import annotations

from typing import TYPE_CHECKING

from sqlalchemy import Boolean, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base, TimestampMixin, UUIDPKMixin
from app.models.enums import UserRole, check_enum

if TYPE_CHECKING:
    from app.models.draft import Draft


class User(UUIDPKMixin, TimestampMixin, Base):
    __tablename__ = "users"

    email: Mapped[str] = mapped_column(String(320), nullable=False, unique=True, index=True)
    full_name: Mapped[str | None] = mapped_column(String(255), nullable=True)
    role: Mapped[UserRole] = mapped_column(
        check_enum(UserRole), nullable=False, server_default=UserRole.ADMIN.value
    )
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true")

    drafts: Mapped[list[Draft]] = relationship(back_populates="created_by", cascade="all, delete-orphan")
