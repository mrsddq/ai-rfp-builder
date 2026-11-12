"""Declarative base and the shared column mixins.

One file, not the ``base_class`` / ``base`` / ``mixins`` trio the original sketch had.
There is no Alembic ``target_metadata`` to feed yet, which was the only reason to
split ``base_class`` (the naked Base) from ``base`` (Base + every model imported for
its side effect). When migrations land, that import-everything module goes in
``app/models/__init__.py``, which already does it.

Mixin names are ``*Mixin`` throughout because every model file already imports them
that way.
"""

from __future__ import annotations

import uuid
from datetime import datetime

from sqlalchemy import Boolean, DateTime, Identity, MetaData, SmallInteger, String, func
from sqlalchemy.dialects.postgresql import UUID as PGUUID
from sqlalchemy.orm import DeclarativeBase, Mapped, declarative_mixin, mapped_column

# Deterministic constraint names, so migrations can drop what they created.
metadata = MetaData(
    naming_convention={
        "ix": "ix_%(table_name)s_%(column_0_N_name)s",
        "uq": "uq_%(table_name)s_%(column_0_N_name)s",
        "ck": "ck_%(table_name)s_%(constraint_name)s",
        "fk": "fk_%(table_name)s_%(column_0_name)s_%(referred_table_name)s",
        "pk": "pk_%(table_name)s",
    }
)


class Base(DeclarativeBase):
    metadata = metadata


@declarative_mixin
class UUIDPKMixin:
    id: Mapped[uuid.UUID] = mapped_column(
        PGUUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )


@declarative_mixin
class TimestampMixin:
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now(), onupdate=func.now()
    )
    """``onupdate`` is Python-side: it fires on ORM flush, not on raw SQL UPDATE.

    A ``set_updated_at()`` trigger belongs in the initial migration for the psql /
    bulk-backfill path. Alembic autogenerate will never produce it -- hand-write it.
    """


@declarative_mixin
class SoftDeleteMixin:
    deleted_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    """Every query on a soft-deleted table must filter this.

    Enforce it in a repository layer plus partial indexes, NOT an invisible global
    session filter -- the invisible kind is impossible to opt out of for the admin
    and reaper paths that legitimately need deleted rows.
    """


@declarative_mixin
class LookupMixin:
    """Shared shape for the admin-editable dropdown tables.

    SMALLINT keys: these hold tens of rows and are referenced from hot tables.
    """

    id: Mapped[int] = mapped_column(SmallInteger, Identity(), primary_key=True)
    code: Mapped[str] = mapped_column(String(64), nullable=False, unique=True)
    name: Mapped[str] = mapped_column(String(255), nullable=False)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, server_default="true")
    sort_order: Mapped[int] = mapped_column(SmallInteger, nullable=False, server_default="0")
