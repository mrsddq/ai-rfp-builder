"""MLflow Model Registry client wrapper.

Provides a production-quality interface to MLflow's tracking and model registry
APIs with retry logic, structured logging, and validation for model lifecycle
transitions.
"""

from __future__ import annotations

import os
from datetime import datetime, timezone
from pathlib import Path
from typing import Any

import boto3
import mlflow
import structlog
from mlflow.entities.model_registry import ModelVersion
from mlflow.exceptions import MlflowException
from mlflow.tracking import MlflowClient
from pydantic import Field
from pydantic_settings import BaseSettings
from tenacity import (
    retry,
    retry_if_exception_type,
    stop_after_attempt,
    wait_exponential,
)

logger = structlog.get_logger(__name__)


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------


class MLflowConfig(BaseSettings):
    """Configuration for the MLflow registry client.

    Values are loaded from environment variables with the MLFLOW_ prefix.
    """

    tracking_uri: str = Field(
        default="http://localhost:5000",
        description="MLflow tracking server URI",
    )
    default_artifact_bucket: str = Field(
        default="mlflow-artifacts",
        description="Default S3 bucket for model artifacts",
    )
    max_retries: int = Field(
        default=3,
        description="Maximum number of retries for transient failures",
    )
    retry_wait_min: float = Field(
        default=1.0,
        description="Minimum wait time (seconds) between retries",
    )
    retry_wait_max: float = Field(
        default=10.0,
        description="Maximum wait time (seconds) between retries",
    )
    aws_region: str = Field(
        default="ap-south-1",
        description="AWS region for S3 access",
    )

    model_config = {"env_prefix": "MLFLOW_"}


# ---------------------------------------------------------------------------
# Custom Exceptions
# ---------------------------------------------------------------------------


class ModelRegistryError(Exception):
    """Base exception for model registry operations."""


class ModelNotFoundError(ModelRegistryError):
    """Raised when a requested model or version does not exist."""

    def __init__(self, name: str, version: str | None = None) -> None:
        self.name = name
        self.version = version
        detail = f"Model '{name}'"
        if version:
            detail += f" version {version}"
        super().__init__(f"{detail} not found in registry")


class InvalidTransitionError(ModelRegistryError):
    """Raised when a stage transition is not permitted."""

    def __init__(
        self, name: str, version: str, current_stage: str, target_stage: str
    ) -> None:
        self.name = name
        self.version = version
        self.current_stage = current_stage
        self.target_stage = target_stage
        super().__init__(
            f"Invalid transition for '{name}' v{version}: "
            f"'{current_stage}' -> '{target_stage}' is not allowed. "
            f"Permitted transitions: Staging->Production, *->Archived."
        )


# ---------------------------------------------------------------------------
# Valid stage transitions
# ---------------------------------------------------------------------------

_VALID_TRANSITIONS: dict[str, set[str]] = {
    "None": {"Staging"},
    "Staging": {"Production", "Archived"},
    "Production": {"Archived"},
    "Archived": set(),
}


# ---------------------------------------------------------------------------
# Client
# ---------------------------------------------------------------------------


class MLflowRegistryClient:
    """Production-grade wrapper around MLflow tracking and model registry APIs.

    Provides model registration, promotion with guardrails, artifact
    downloading via S3, and model comparison utilities.

    Args:
        config: Optional MLflowConfig instance. If not provided, configuration
            is loaded from environment variables.
    """

    def __init__(self, config: MLflowConfig | None = None) -> None:
        self._config = config or MLflowConfig()
        mlflow.set_tracking_uri(self._config.tracking_uri)
        self._client = MlflowClient(tracking_uri=self._config.tracking_uri)
        self._s3 = boto3.client("s3", region_name=self._config.aws_region)
        self._log = logger.bind(tracking_uri=self._config.tracking_uri)
        self._log.info("mlflow_registry_client.initialized")

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def register_model(
        self,
        model_uri: str,
        name: str,
        tags: dict[str, str] | None = None,
        description: str | None = None,
    ) -> ModelVersion:
        """Register a new model version in the MLflow model registry.

        If the registered model does not yet exist it will be created
        automatically.

        Args:
            model_uri: URI of the model artifact (e.g. runs:/<run_id>/model).
            name: Registered model name.
            tags: Optional tags to attach to the model version.
            description: Optional human-readable description.

        Returns:
            The newly created ModelVersion object.

        Raises:
            ModelRegistryError: If registration fails after retries.
        """
        self._log.info(
            "mlflow_registry_client.register_model.start",
            model_uri=model_uri,
            name=name,
        )

        try:
            # Ensure the registered model exists
            try:
                self._client.get_registered_model(name)
            except MlflowException:
                self._client.create_registered_model(
                    name=name,
                    description=description or "",
                    tags=tags or {},
                )
                self._log.info(
                    "mlflow_registry_client.registered_model_created", name=name
                )

            # Create new version
            mv = self._client.create_model_version(
                name=name,
                source=model_uri,
                description=description or "",
                tags=tags or {},
            )

            self._log.info(
                "mlflow_registry_client.register_model.success",
                name=name,
                version=mv.version,
            )
            return mv

        except MlflowException as exc:
            self._log.error(
                "mlflow_registry_client.register_model.failed",
                name=name,
                error=str(exc),
            )
            raise ModelRegistryError(
                f"Failed to register model '{name}': {exc}"
            ) from exc

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def promote_model(
        self,
        name: str,
        version: str,
        target_stage: str,
    ) -> ModelVersion:
        """Promote a model version to a target stage with transition validation.

        Only the following transitions are allowed:
          - None -> Staging
          - Staging -> Production
          - Any -> Archived

        Args:
            name: Registered model name.
            version: Model version number (as string).
            target_stage: Target stage (Staging, Production, Archived).

        Returns:
            Updated ModelVersion after transition.

        Raises:
            ModelNotFoundError: If the model or version does not exist.
            InvalidTransitionError: If the transition is not permitted.
        """
        self._log.info(
            "mlflow_registry_client.promote_model.start",
            name=name,
            version=version,
            target_stage=target_stage,
        )

        mv = self._get_model_version(name, version)
        current_stage = mv.current_stage or "None"

        # Validate transition
        allowed = _VALID_TRANSITIONS.get(current_stage, set())
        if target_stage not in allowed:
            raise InvalidTransitionError(name, version, current_stage, target_stage)

        try:
            updated_mv = self._client.transition_model_version_stage(
                name=name,
                version=version,
                stage=target_stage,
                archive_existing_versions=(target_stage == "Production"),
            )
            self._log.info(
                "mlflow_registry_client.promote_model.success",
                name=name,
                version=version,
                from_stage=current_stage,
                to_stage=target_stage,
            )
            return updated_mv

        except MlflowException as exc:
            self._log.error(
                "mlflow_registry_client.promote_model.failed",
                name=name,
                version=version,
                error=str(exc),
            )
            raise ModelRegistryError(
                f"Failed to promote '{name}' v{version} to {target_stage}: {exc}"
            ) from exc

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def get_latest_version(
        self,
        name: str,
        stage: str | None = None,
    ) -> ModelVersion:
        """Get the latest model version, optionally filtered by stage.

        Args:
            name: Registered model name.
            stage: Optional stage filter (e.g. 'Production', 'Staging').

        Returns:
            The latest ModelVersion matching the criteria.

        Raises:
            ModelNotFoundError: If no versions are found matching the criteria.
        """
        self._log.info(
            "mlflow_registry_client.get_latest_version",
            name=name,
            stage=stage,
        )

        stages = [stage] if stage else None

        try:
            versions = self._client.get_latest_versions(name, stages=stages)
        except MlflowException as exc:
            if "RESOURCE_DOES_NOT_EXIST" in str(exc):
                raise ModelNotFoundError(name) from exc
            raise ModelRegistryError(
                f"Failed to query versions for '{name}': {exc}"
            ) from exc

        if not versions:
            raise ModelNotFoundError(name)

        # Return the highest version number
        latest = max(versions, key=lambda v: int(v.version))
        self._log.info(
            "mlflow_registry_client.get_latest_version.result",
            name=name,
            version=latest.version,
            stage=latest.current_stage,
        )
        return latest

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def download_model_artifacts(
        self,
        name: str,
        version: str,
        destination_path: str | Path,
    ) -> Path:
        """Download model artifacts to a local directory.

        Attempts to download via MLflow first. If the artifact source is on S3,
        falls back to direct S3 download using boto3.

        Args:
            name: Registered model name.
            version: Model version number (as string).
            destination_path: Local directory to download artifacts into.

        Returns:
            Path to the downloaded artifacts directory.

        Raises:
            ModelNotFoundError: If the model version does not exist.
            ModelRegistryError: If download fails.
        """
        destination = Path(destination_path)
        destination.mkdir(parents=True, exist_ok=True)

        self._log.info(
            "mlflow_registry_client.download_model_artifacts.start",
            name=name,
            version=version,
            destination=str(destination),
        )

        mv = self._get_model_version(name, version)
        source_uri = mv.source

        try:
            if source_uri.startswith("s3://"):
                return self._download_from_s3(source_uri, destination)
            else:
                local_path = self._client.download_artifacts(
                    run_id=mv.run_id,
                    path="",
                    dst_path=str(destination),
                )
                self._log.info(
                    "mlflow_registry_client.download_model_artifacts.success",
                    path=local_path,
                )
                return Path(local_path)

        except Exception as exc:
            self._log.error(
                "mlflow_registry_client.download_model_artifacts.failed",
                name=name,
                version=version,
                error=str(exc),
            )
            raise ModelRegistryError(
                f"Failed to download artifacts for '{name}' v{version}: {exc}"
            ) from exc

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def compare_models(
        self,
        name: str,
        version_a: str,
        version_b: str,
    ) -> dict[str, Any]:
        """Compare metrics between two model versions.

        Fetches the logged metrics for both versions and returns a structured
        comparison including deltas and percentage changes.

        Args:
            name: Registered model name.
            version_a: First version for comparison.
            version_b: Second version for comparison.

        Returns:
            Dictionary with structure::

                {
                    "version_a": {"version": str, "metrics": dict},
                    "version_b": {"version": str, "metrics": dict},
                    "comparison": {
                        metric_name: {
                            "a": float, "b": float,
                            "delta": float, "pct_change": float
                        }
                    },
                    "timestamp": str
                }

        Raises:
            ModelNotFoundError: If either version does not exist.
            ModelRegistryError: If metric retrieval fails.
        """
        self._log.info(
            "mlflow_registry_client.compare_models.start",
            name=name,
            version_a=version_a,
            version_b=version_b,
        )

        mv_a = self._get_model_version(name, version_a)
        mv_b = self._get_model_version(name, version_b)

        try:
            metrics_a = self._get_run_metrics(mv_a.run_id)
            metrics_b = self._get_run_metrics(mv_b.run_id)
        except MlflowException as exc:
            raise ModelRegistryError(
                f"Failed to retrieve metrics for comparison: {exc}"
            ) from exc

        # Build comparison
        all_metric_keys = set(metrics_a.keys()) | set(metrics_b.keys())
        comparison: dict[str, dict[str, Any]] = {}

        for key in sorted(all_metric_keys):
            val_a = metrics_a.get(key)
            val_b = metrics_b.get(key)
            entry: dict[str, Any] = {"a": val_a, "b": val_b}

            if val_a is not None and val_b is not None:
                delta = val_b - val_a
                entry["delta"] = delta
                entry["pct_change"] = (
                    (delta / val_a * 100.0) if val_a != 0 else None
                )
            else:
                entry["delta"] = None
                entry["pct_change"] = None

            comparison[key] = entry

        result = {
            "version_a": {"version": version_a, "metrics": metrics_a},
            "version_b": {"version": version_b, "metrics": metrics_b},
            "comparison": comparison,
            "timestamp": datetime.now(timezone.utc).isoformat(),
        }

        self._log.info(
            "mlflow_registry_client.compare_models.success",
            name=name,
            metrics_compared=len(comparison),
        )
        return result

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def list_models(self, prefix: str | None = None) -> list[dict[str, Any]]:
        """List registered models, optionally filtered by name prefix.

        Args:
            prefix: Optional prefix to filter model names.

        Returns:
            List of dictionaries with model metadata including name,
            description, latest versions, tags, and timestamps.
        """
        self._log.info(
            "mlflow_registry_client.list_models",
            prefix=prefix,
        )

        try:
            if prefix:
                filter_string = f"name LIKE '{prefix}%'"
                registered_models = self._client.search_registered_models(
                    filter_string=filter_string
                )
            else:
                registered_models = self._client.search_registered_models()

            results = []
            for rm in registered_models:
                results.append(
                    {
                        "name": rm.name,
                        "description": rm.description,
                        "tags": rm.tags,
                        "latest_versions": [
                            {
                                "version": v.version,
                                "stage": v.current_stage,
                                "status": v.status,
                            }
                            for v in (rm.latest_versions or [])
                        ],
                        "creation_timestamp": rm.creation_timestamp,
                        "last_updated_timestamp": rm.last_updated_timestamp,
                    }
                )

            self._log.info(
                "mlflow_registry_client.list_models.result",
                count=len(results),
            )
            return results

        except MlflowException as exc:
            self._log.error(
                "mlflow_registry_client.list_models.failed",
                error=str(exc),
            )
            raise ModelRegistryError(
                f"Failed to list registered models: {exc}"
            ) from exc

    @retry(
        retry=retry_if_exception_type((ConnectionError, TimeoutError)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=1, max=10),
        reraise=True,
    )
    def transition_with_approval(
        self,
        name: str,
        version: str,
        target_stage: str,
        approver: str,
    ) -> ModelVersion:
        """Transition a model version with an approval audit trail.

        Performs the same validation as promote_model but additionally logs
        the approver identity and timestamp as tags on the model version for
        audit purposes.

        Args:
            name: Registered model name.
            version: Model version number (as string).
            target_stage: Target stage (Staging, Production, Archived).
            approver: Identifier of the person or system approving the transition.

        Returns:
            Updated ModelVersion after transition.

        Raises:
            ModelNotFoundError: If the model or version does not exist.
            InvalidTransitionError: If the transition is not permitted.
            ValueError: If approver is empty.
        """
        if not approver or not approver.strip():
            raise ValueError("Approver must be a non-empty identifier")

        self._log.info(
            "mlflow_registry_client.transition_with_approval.start",
            name=name,
            version=version,
            target_stage=target_stage,
            approver=approver,
        )

        # Perform the promotion (includes validation)
        updated_mv = self.promote_model(name, version, target_stage)

        # Log approval metadata as tags
        approval_timestamp = datetime.now(timezone.utc).isoformat()
        self._client.set_model_version_tag(
            name=name,
            version=version,
            key="approval.approver",
            value=approver,
        )
        self._client.set_model_version_tag(
            name=name,
            version=version,
            key="approval.timestamp",
            value=approval_timestamp,
        )
        self._client.set_model_version_tag(
            name=name,
            version=version,
            key="approval.target_stage",
            value=target_stage,
        )

        self._log.info(
            "mlflow_registry_client.transition_with_approval.success",
            name=name,
            version=version,
            target_stage=target_stage,
            approver=approver,
            approval_timestamp=approval_timestamp,
        )
        return updated_mv

    # ------------------------------------------------------------------
    # Private helpers
    # ------------------------------------------------------------------

    def _get_model_version(self, name: str, version: str) -> ModelVersion:
        """Fetch a specific model version or raise ModelNotFoundError."""
        try:
            mv = self._client.get_model_version(name=name, version=version)
            return mv
        except MlflowException as exc:
            if "RESOURCE_DOES_NOT_EXIST" in str(exc):
                raise ModelNotFoundError(name, version) from exc
            raise ModelRegistryError(
                f"Error fetching model version '{name}' v{version}: {exc}"
            ) from exc

    def _get_run_metrics(self, run_id: str) -> dict[str, float]:
        """Retrieve all metrics from a run."""
        run = self._client.get_run(run_id)
        return dict(run.data.metrics)

    def _download_from_s3(self, s3_uri: str, destination: Path) -> Path:
        """Download artifacts directly from S3.

        Args:
            s3_uri: S3 URI in the form s3://bucket/prefix.
            destination: Local directory to download into.

        Returns:
            Path to the downloaded directory.
        """
        # Parse s3://bucket/key format
        path_part = s3_uri.replace("s3://", "")
        bucket = path_part.split("/")[0]
        prefix = "/".join(path_part.split("/")[1:])

        self._log.info(
            "mlflow_registry_client._download_from_s3",
            bucket=bucket,
            prefix=prefix,
        )

        paginator = self._s3.get_paginator("list_objects_v2")
        pages = paginator.paginate(Bucket=bucket, Prefix=prefix)

        downloaded_count = 0
        for page in pages:
            for obj in page.get("Contents", []):
                key = obj["Key"]
                # Compute relative path from prefix
                relative = key[len(prefix) :].lstrip("/")
                if not relative:
                    relative = os.path.basename(key)

                local_file = destination / relative
                local_file.parent.mkdir(parents=True, exist_ok=True)

                self._s3.download_file(bucket, key, str(local_file))
                downloaded_count += 1

        self._log.info(
            "mlflow_registry_client._download_from_s3.complete",
            files_downloaded=downloaded_count,
            destination=str(destination),
        )
        return destination
