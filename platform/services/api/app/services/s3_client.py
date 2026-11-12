"""S3-compatible storage client for brief uploads."""

from __future__ import annotations

import logging
from typing import TYPE_CHECKING

import boto3
from botocore.config import Config
from botocore.exceptions import ClientError

from app.core.config import get_settings

if TYPE_CHECKING:
    from mypy_boto3_s3 import S3Client

logger = logging.getLogger(__name__)


class S3Client:
    """S3-compatible client (AWS S3, LocalStack, Wasabi, etc.)."""

    def __init__(self) -> None:
        self.settings = get_settings()
        self._client: S3Client | None = None
        self._bucket_created = False

    @property
    def client(self) -> S3Client:
        """Lazy-init boto3 S3 client."""
        if self._client is None:
            config = Config(signature_version="s3v4")
            kwargs = {
                "service_name": "s3",
                "region_name": self.settings.s3_region,
                "aws_access_key_id": self.settings.s3_access_key_id,
                "aws_secret_access_key": self.settings.s3_secret_access_key,
                "config": config,
            }
            if self.settings.s3_endpoint_url:
                kwargs["endpoint_url"] = self.settings.s3_endpoint_url

            self._client = boto3.client(**kwargs)

        return self._client

    async def ensure_bucket_exists(self) -> None:
        """Create S3 bucket if it doesn't exist (idempotent, LocalStack only)."""
        if self._bucket_created:
            return

        try:
            self.client.head_bucket(Bucket=self.settings.s3_bucket_name)
            logger.info(f"S3 bucket '{self.settings.s3_bucket_name}' already exists")
        except ClientError as e:
            if e.response["Error"]["Code"] == "404":
                self.client.create_bucket(Bucket=self.settings.s3_bucket_name)
                logger.info(f"Created S3 bucket '{self.settings.s3_bucket_name}'")
            else:
                raise

        self._bucket_created = True

    def generate_presigned_put_url(
        self, storage_key: str, content_type: str, expiry_seconds: int | None = None
    ) -> str:
        """Generate pre-signed PUT URL for client upload."""
        expiry = expiry_seconds or self.settings.s3_presigned_expiry_seconds

        url = self.client.generate_presigned_url(
            "put_object",
            Params={
                "Bucket": self.settings.s3_bucket_name,
                "Key": storage_key,
                "ContentType": content_type,
            },
            ExpiresIn=expiry,
        )
        return url

    def head_object(self, storage_key: str) -> dict | None:
        """Get object metadata (content-type, size). Returns None if not found."""
        try:
            response = self.client.head_object(
                Bucket=self.settings.s3_bucket_name, Key=storage_key
            )
            return {
                "content_type": response.get("ContentType", "application/octet-stream"),
                "size_bytes": response.get("ContentLength", 0),
            }
        except ClientError as e:
            if e.response["Error"]["Code"] == "404":
                return None
            raise

    def get_object_bytes(self, storage_key: str, num_bytes: int = 512) -> bytes:
        """Read first N bytes of object for magic-byte verification."""
        response = self.client.get_object(
            Bucket=self.settings.s3_bucket_name, Key=storage_key
        )
        return response["Body"].read(num_bytes)

    def upload_file(self, storage_key: str, content: bytes, content_type: str) -> None:
        """Upload file content to S3."""
        self.client.put_object(
            Bucket=self.settings.s3_bucket_name,
            Key=storage_key,
            Body=content,
            ContentType=content_type,
        )

    def generate_presigned_get_url(self, storage_key: str, expiry_seconds: int = 3600) -> str:
        """Generate presigned GET URL for downloading file from S3."""
        url = self.client.generate_presigned_url(
            "get_object",
            Params={"Bucket": self.settings.s3_bucket_name, "Key": storage_key},
            ExpiresIn=expiry_seconds,
        )
        return url


# Global singleton
_s3_client: S3Client | None = None


def get_s3_client() -> S3Client:
    """Get or create S3 client singleton."""
    global _s3_client
    if _s3_client is None:
        _s3_client = S3Client()
    return _s3_client
