"""Storage backend protocol."""

from __future__ import annotations

from abc import ABC, abstractmethod
from pathlib import Path


class StorageBackend(ABC):
    """Storage interface for file uploads."""

    @abstractmethod
    def save(self, key: str, content: bytes) -> None:
        """Save file content."""
        pass

    @abstractmethod
    def load(self, key: str) -> bytes:
        """Load file content."""
        pass

    @abstractmethod
    def delete(self, key: str) -> None:
        """Delete file."""
        pass

    @abstractmethod
    def generate_key(self, draft_id: str, filename: str) -> str:
        """Generate storage key from draft_id and filename."""
        pass

    @abstractmethod
    def get_path(self, key: str) -> str:
        """Get local or remote path for a key."""
        pass


def get_storage() -> StorageBackend:
    """Get configured storage backend."""
    from app.services.storage.local import LocalDiskStorage

    return LocalDiskStorage()
