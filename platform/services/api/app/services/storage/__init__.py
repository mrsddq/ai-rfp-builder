"""Storage backends."""

from app.services.storage.base import StorageBackend, get_storage
from app.services.storage.local import LocalDiskStorage

__all__ = ["StorageBackend", "get_storage", "LocalDiskStorage"]
