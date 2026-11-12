"""EvidentlyAI Drift Detection Monitor.

Production-grade drift detection module designed to run as a Kubernetes CronJob.
Monitors model input/output distribution drift by comparing current inference data
against a reference dataset using EvidentlyAI's statistical tests.

Architecture:
    - Loads reference and current data from S3 as pandas DataFrames
    - Runs DataDriftPreset and TargetDriftPreset reports via Evidently
    - Evaluates column-level drift scores against configurable thresholds
    - Publishes alerts to AWS SNS when drift is detected
    - Persists full drift reports as JSON to S3 for historical analysis

Environment Variables:
    S3_BUCKET: S3 bucket containing data and reports
    REFERENCE_DATA_KEY: S3 key for the reference dataset (CSV/Parquet)
    CURRENT_DATA_KEY: S3 key for the current inference dataset (CSV/Parquet)
    SNS_TOPIC_ARN: ARN of the SNS topic for drift alerts
    DRIFT_THRESHOLD: p-value threshold below which drift is flagged (default: 0.05)
    MODEL_NAME: Identifier for the model being monitored
    AWS_REGION: AWS region (default: ap-south-1)
    REPORT_PREFIX: S3 prefix for storing drift reports (default: drift-reports/)
"""

from __future__ import annotations

import io
import json
import sys
from datetime import datetime, timezone
from typing import Any

import boto3
import pandas as pd
import structlog
from evidently import ColumnMapping
from evidently.metric_preset import DataDriftPreset, TargetDriftPreset
from evidently.report import Report
from pydantic import Field
from pydantic_settings import BaseSettings
from tenacity import (
    retry,
    retry_if_exception_type,
    stop_after_attempt,
    wait_exponential,
)

logger = structlog.get_logger(__name__)


class DriftMonitorConfig(BaseSettings):
    """Configuration for the drift detection monitor.

    All values are sourced from environment variables. Pydantic-settings handles
    parsing, validation, and type coercion automatically.
    """

    s3_bucket: str = Field(description="S3 bucket for data and reports")
    reference_data_key: str = Field(description="S3 object key for reference dataset")
    current_data_key: str = Field(description="S3 object key for current inference data")
    sns_topic_arn: str = Field(description="ARN of the SNS topic for alerts")
    drift_threshold: float = Field(
        default=0.05,
        description="Drift score threshold; columns with p-value below this are flagged",
    )
    model_name: str = Field(description="Model identifier for labeling reports and alerts")
    aws_region: str = Field(default="ap-south-1", description="AWS region")
    report_prefix: str = Field(
        default="drift-reports/",
        description="S3 key prefix for storing historical drift reports",
    )
    target_column: str | None = Field(
        default=None,
        description="Name of the target/prediction column. If None, target drift is skipped.",
    )

    class Config:
        env_prefix = ""
        case_sensitive = False


class DriftMonitor:
    """Orchestrates drift detection using EvidentlyAI.

    This class encapsulates the full drift detection workflow: data loading,
    report generation, threshold evaluation, alerting, and report persistence.

    Args:
        config: Validated DriftMonitorConfig instance.
    """

    def __init__(self, config: DriftMonitorConfig) -> None:
        self.config = config
        self.s3_client = boto3.client("s3", region_name=config.aws_region)
        self.sns_client = boto3.client("sns", region_name=config.aws_region)
        self.log = logger.bind(model_name=config.model_name)

    @retry(
        retry=retry_if_exception_type((IOError, boto3.exceptions.Boto3Error)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=2, max=30),
        reraise=True,
    )
    def _load_dataframe_from_s3(self, key: str) -> pd.DataFrame:
        """Load a dataset from S3 into a pandas DataFrame.

        Supports CSV and Parquet formats based on file extension.

        Args:
            key: S3 object key pointing to the dataset.

        Returns:
            DataFrame containing the loaded data.

        Raises:
            IOError: If the S3 object cannot be retrieved.
            ValueError: If the file format is not supported.
        """
        self.log.info("loading_data_from_s3", bucket=self.config.s3_bucket, key=key)

        try:
            response = self.s3_client.get_object(
                Bucket=self.config.s3_bucket, Key=key
            )
            body = response["Body"].read()
        except Exception as exc:
            self.log.error("s3_download_failed", key=key, error=str(exc))
            raise IOError(f"Failed to download s3://{self.config.s3_bucket}/{key}") from exc

        if key.endswith(".parquet"):
            df = pd.read_parquet(io.BytesIO(body))
        elif key.endswith(".csv"):
            df = pd.read_csv(io.BytesIO(body))
        else:
            raise ValueError(
                f"Unsupported file format for key '{key}'. Use .csv or .parquet."
            )

        self.log.info("data_loaded", key=key, rows=len(df), columns=list(df.columns))
        return df

    def _build_column_mapping(self, df: pd.DataFrame) -> ColumnMapping:
        """Build an Evidently ColumnMapping based on config and data schema.

        Args:
            df: DataFrame to infer column types from.

        Returns:
            Configured ColumnMapping instance.
        """
        column_mapping = ColumnMapping()
        if self.config.target_column and self.config.target_column in df.columns:
            column_mapping.target = self.config.target_column
        return column_mapping

    def run_drift_report(
        self, reference_df: pd.DataFrame, current_df: pd.DataFrame
    ) -> dict[str, Any]:
        """Generate drift detection reports using Evidently presets.

        Runs DataDriftPreset on all feature columns and optionally runs
        TargetDriftPreset if a target column is configured.

        Args:
            reference_df: Reference (training/baseline) dataset.
            current_df: Current (inference/production) dataset.

        Returns:
            Dictionary containing the full Evidently report in JSON-serializable form.
        """
        self.log.info("running_drift_report")

        column_mapping = self._build_column_mapping(reference_df)

        metrics = [DataDriftPreset()]
        if (
            self.config.target_column
            and self.config.target_column in reference_df.columns
            and self.config.target_column in current_df.columns
        ):
            metrics.append(TargetDriftPreset())

        report = Report(metrics=metrics)
        report.run(
            reference_data=reference_df,
            current_data=current_df,
            column_mapping=column_mapping,
        )

        report_dict = report.as_dict()
        self.log.info("drift_report_generated")
        return report_dict

    def evaluate_drift(self, report_dict: dict[str, Any]) -> dict[str, Any]:
        """Evaluate drift report against configured thresholds.

        Inspects column-level drift scores from the report and flags any column
        whose drift score (p-value) falls below the configured threshold.

        Args:
            report_dict: Evidently report dictionary (from Report.as_dict()).

        Returns:
            Dictionary with keys:
                - drift_detected (bool): Whether any column exceeded threshold.
                - drifted_columns (list[str]): Names of columns with drift.
                - column_scores (dict[str, float]): Per-column drift scores.
                - dataset_drift (bool): Overall dataset-level drift flag from Evidently.
        """
        drifted_columns: list[str] = []
        column_scores: dict[str, float] = {}
        dataset_drift = False

        for metric_result in report_dict.get("metrics", []):
            metric_id = metric_result.get("metric", "")

            if metric_id == "DataDriftTable":
                result_data = metric_result.get("result", {})
                dataset_drift = result_data.get("dataset_drift", False)
                drift_by_columns = result_data.get("drift_by_columns", {})

                for col_name, col_data in drift_by_columns.items():
                    score = col_data.get("drift_score", 1.0)
                    column_scores[col_name] = score
                    if score < self.config.drift_threshold:
                        drifted_columns.append(col_name)

        drift_detected = len(drifted_columns) > 0 or dataset_drift

        self.log.info(
            "drift_evaluation_complete",
            drift_detected=drift_detected,
            drifted_columns=drifted_columns,
            threshold=self.config.drift_threshold,
        )

        return {
            "drift_detected": drift_detected,
            "drifted_columns": drifted_columns,
            "column_scores": column_scores,
            "dataset_drift": dataset_drift,
        }

    @retry(
        retry=retry_if_exception_type((IOError, boto3.exceptions.Boto3Error)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=2, max=15),
        reraise=True,
    )
    def send_alert(self, evaluation: dict[str, Any]) -> None:
        """Publish a drift alert to AWS SNS.

        Constructs a structured alert message and publishes it to the configured
        SNS topic. Only called when drift is detected.

        Args:
            evaluation: Drift evaluation results from evaluate_drift().
        """
        timestamp = datetime.now(timezone.utc).isoformat()
        subject = f"[DRIFT ALERT] {self.config.model_name} - Distribution Drift Detected"

        message = {
            "model_name": self.config.model_name,
            "timestamp": timestamp,
            "drift_detected": evaluation["drift_detected"],
            "dataset_drift": evaluation["dataset_drift"],
            "drifted_columns": evaluation["drifted_columns"],
            "threshold": self.config.drift_threshold,
            "column_scores": evaluation["column_scores"],
            "severity": "HIGH" if len(evaluation["drifted_columns"]) > 3 else "MEDIUM",
        }

        self.log.info("sending_drift_alert", topic_arn=self.config.sns_topic_arn)

        try:
            self.sns_client.publish(
                TopicArn=self.config.sns_topic_arn,
                Subject=subject[:100],  # SNS subject limit
                Message=json.dumps(message, indent=2, default=str),
                MessageAttributes={
                    "model_name": {
                        "DataType": "String",
                        "StringValue": self.config.model_name,
                    },
                    "severity": {
                        "DataType": "String",
                        "StringValue": message["severity"],
                    },
                },
            )
            self.log.info("drift_alert_sent")
        except Exception as exc:
            self.log.error("sns_publish_failed", error=str(exc))
            raise IOError("Failed to publish SNS alert") from exc

    @retry(
        retry=retry_if_exception_type((IOError, boto3.exceptions.Boto3Error)),
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=1, min=2, max=15),
        reraise=True,
    )
    def store_report(self, report_dict: dict[str, Any], evaluation: dict[str, Any]) -> str:
        """Persist the drift report and evaluation to S3 as JSON.

        Reports are stored with a timestamp-based key for historical tracking
        and audit purposes.

        Args:
            report_dict: Full Evidently report dictionary.
            evaluation: Drift evaluation results.

        Returns:
            S3 key where the report was stored.
        """
        timestamp = datetime.now(timezone.utc).strftime("%Y/%m/%d/%H%M%S")
        report_key = (
            f"{self.config.report_prefix}{self.config.model_name}/{timestamp}_drift_report.json"
        )

        payload = {
            "model_name": self.config.model_name,
            "generated_at": datetime.now(timezone.utc).isoformat(),
            "config": {
                "drift_threshold": self.config.drift_threshold,
                "reference_data_key": self.config.reference_data_key,
                "current_data_key": self.config.current_data_key,
            },
            "evaluation": evaluation,
            "evidently_report": report_dict,
        }

        self.log.info("storing_drift_report", key=report_key)

        try:
            self.s3_client.put_object(
                Bucket=self.config.s3_bucket,
                Key=report_key,
                Body=json.dumps(payload, default=str),
                ContentType="application/json",
            )
            self.log.info("drift_report_stored", key=report_key)
        except Exception as exc:
            self.log.error("s3_upload_failed", key=report_key, error=str(exc))
            raise IOError(f"Failed to upload report to s3://{self.config.s3_bucket}/{report_key}") from exc

        return report_key

    def execute(self) -> None:
        """Execute the full drift detection pipeline.

        Orchestrates the end-to-end workflow:
            1. Load reference and current datasets from S3
            2. Run Evidently drift reports
            3. Evaluate drift against thresholds
            4. Store the report in S3
            5. Send an alert if drift is detected

        Raises:
            Exception: Propagates any unrecoverable errors after retries are exhausted.
        """
        self.log.info(
            "drift_detection_started",
            bucket=self.config.s3_bucket,
            reference_key=self.config.reference_data_key,
            current_key=self.config.current_data_key,
        )

        # Step 1: Load data
        reference_df = self._load_dataframe_from_s3(self.config.reference_data_key)
        current_df = self._load_dataframe_from_s3(self.config.current_data_key)

        # Step 2: Run drift report
        report_dict = self.run_drift_report(reference_df, current_df)

        # Step 3: Evaluate drift
        evaluation = self.evaluate_drift(report_dict)

        # Step 4: Store report
        report_key = self.store_report(report_dict, evaluation)

        # Step 5: Alert if drift detected
        if evaluation["drift_detected"]:
            self.log.warning(
                "drift_detected",
                drifted_columns=evaluation["drifted_columns"],
                dataset_drift=evaluation["dataset_drift"],
            )
            self.send_alert(evaluation)
        else:
            self.log.info("no_drift_detected", report_key=report_key)

        self.log.info("drift_detection_completed", report_key=report_key)


def main() -> None:
    """Entry point for the drift detection CronJob container.

    Initializes structured logging, loads configuration from environment variables,
    and executes the drift detection pipeline. Exits with code 1 on failure to
    signal the Kubernetes Job controller.
    """
    structlog.configure(
        processors=[
            structlog.contextvars.merge_contextvars,
            structlog.processors.add_log_level,
            structlog.processors.TimeStamper(fmt="iso"),
            structlog.processors.StackInfoRenderer(),
            structlog.processors.format_exc_info,
            structlog.processors.JSONRenderer(),
        ],
        wrapper_class=structlog.make_filtering_bound_logger(0),
        context_class=dict,
        logger_factory=structlog.PrintLoggerFactory(),
        cache_logger_on_first_use=True,
    )

    log = structlog.get_logger("drift_monitor.main")
    log.info("initializing_drift_monitor")

    try:
        config = DriftMonitorConfig()  # type: ignore[call-arg]
    except Exception as exc:
        log.error("configuration_error", error=str(exc))
        sys.exit(1)

    try:
        monitor = DriftMonitor(config)
        monitor.execute()
    except Exception as exc:
        log.error("drift_detection_failed", error=str(exc), exc_info=True)
        sys.exit(1)

    log.info("drift_monitor_exiting_successfully")


if __name__ == "__main__":
    main()
