"""Application settings."""

from __future__ import annotations

from functools import lru_cache
from typing import Literal

from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    env: Literal["local", "dev", "staging", "prod"] = "local"
    debug: bool = False

    database_url: str = "postgresql+asyncpg://rfp:rfp_dev_password@localhost:5433/rfp_tool"
    db_echo: bool = False

    max_upload_bytes: int = 5 * 1024 * 1024
    allowed_upload_mime_types: list[str] = [
        "application/pdf",
        "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        "image/jpeg",
        "image/png",
        "image/tiff",
    ]

    extraction_service_url: str = "http://host.docker.internal:8010"
    extraction_service_timeout: int = 60

    ai_service_url: str = "http://host.docker.internal:8020"
    ai_service_timeout: int = 60

    celery_broker_url: str = "amqp://guest:guest@localhost:5672//"

    s3_endpoint_url: str | None = None
    s3_access_key_id: str = "minioadmin"
    s3_secret_access_key: str = "minioadmin"
    s3_region: str = "us-east-1"
    s3_bucket_name: str = "rfp-uploads"
    s3_presigned_expiry_seconds: int = 15 * 60

    @field_validator("database_url")
    @classmethod
    def _must_be_asyncpg(cls, v: str) -> str:
        if not v.startswith("postgresql+asyncpg://"):
            raise ValueError("database_url must use the asyncpg driver")
        return v


@lru_cache
def get_settings() -> Settings:
    return Settings()
