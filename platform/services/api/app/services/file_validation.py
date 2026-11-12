"""File validation: magic bytes and content-type verification."""

from __future__ import annotations

# Magic byte signatures for common file types
MAGIC_BYTES = {
    b"%PDF": ("application/pdf", "PDF"),
    b"PK\x03\x04": (
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "DOCX",
    ),
    b"\xff\xd8\xff": ("image/jpeg", "JPEG"),
    b"\x89PNG\r\n\x1a\n": ("image/png", "PNG"),
    b"II\x2a\x00": ("image/tiff", "TIFF"),
    b"MM\x00\x2a": ("image/tiff", "TIFF"),
}


def validate_magic_bytes(
    file_bytes: bytes, declared_content_type: str
) -> tuple[bool, str | None]:
    """Verify file signature matches declared content type.

    Returns (is_valid, failure_reason).
    failure_reason is None if valid, otherwise a short human-readable string.
    """
    if not file_bytes:
        return False, "File appears empty"

    detected_type = None
    for magic, (expected_type, file_desc) in MAGIC_BYTES.items():
        if file_bytes.startswith(magic):
            detected_type = expected_type
            break

    if detected_type is None:
        return False, "Unrecognized file format (magic bytes not matched)"

    if detected_type != declared_content_type:
        return (
            False,
            f"Content-type mismatch: declared {declared_content_type}, detected {detected_type}",
        )

    return True, None
