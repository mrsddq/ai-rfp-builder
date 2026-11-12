"""Local disk storage backend."""

from __future__ import annotations

import uuid
from pathlib import Path

from app.services.storage.base import StorageBackend


class LocalDiskStorage(StorageBackend):
    """Store files on local disk."""

    def __init__(self, base_dir: str = "/tmp/rfp_uploads"):
        self.base_dir = Path(base_dir)
        self.base_dir.mkdir(parents=True, exist_ok=True)

    def save(self, key: str, content: bytes) -> None:
        """Save file to disk."""
        path = self.base_dir / key
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content)

    def load(self, key: str) -> bytes:
        """Load file from disk."""
        path = self.base_dir / key
        return path.read_bytes()

    def delete(self, key: str) -> None:
        """Delete file from disk."""
        path = self.base_dir / key
        if path.exists():
            path.unlink()

    def generate_key(self, draft_id: str, filename: str) -> str:
        """Generate storage key: draft/{id}/{uuid}_{filename}."""
        uid = str(uuid.uuid4())[:8]
        return f"drafts/{draft_id}/{uid}_{filename}"

    def get_path(self, key: str) -> str:
        """Get full file path."""
        return str(self.base_dir / key)
