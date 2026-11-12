

from __future__ import annotations

from typing import Any

from fastapi.encoders import jsonable_encoder
from fastapi.responses import JSONResponse


class APIResponse(JSONResponse):
    """JSONResponse pre-shaped into the standard envelope."""

    def __init__(
        self,
        *,
        data: Any = None,
        message: str = "Success",
        status_code: int = 200,
        errors: Any = None,
        success: bool | None = None,
        headers: dict[str, str] | None = None,
    ) -> None:
        # success defaults from status_code unless the caller overrides it --
        # lets error_response() force success=False even on a 2xx if that's ever needed.
        resolved_success = success if success is not None else status_code < 400

        content = {
            "success": resolved_success,
            "status_code": status_code,
            "message": message,
            "data": jsonable_encoder(data),
            "errors": jsonable_encoder(errors),
        }
        super().__init__(content=content, status_code=status_code, headers=headers)


def success_response(
    data: Any = None,
    message: str = "Success",
    status_code: int = 200,
) -> APIResponse:
    """Wrap a successful result. Use for the common 200/201 cases."""
    return APIResponse(data=data, message=message, status_code=status_code, errors=None)


def error_response(
    message: str = "An error occurred",
    errors: Any = None,
    status_code: int = 400,
) -> APIResponse:
    """Wrap a failure. ``errors`` carries structured detail (field errors, etc.);
    ``message`` stays a short, human-readable summary.
    """
    return APIResponse(data=None, message=message, status_code=status_code, errors=errors)
