"""
MLOps Infrastructure Health Check Script.

Validates all MLOps services are running and responsive.
Exits with code 0 if all healthy, 1 if any service is unhealthy.
"""

from __future__ import annotations

import argparse
import json
import sys
import time
from datetime import datetime, timezone
from typing import Optional

import httpx
import structlog
from pydantic import BaseModel, Field
from pydantic_settings import BaseSettings, SettingsConfigDict
from tenacity import retry, stop_after_attempt, wait_exponential

logger = structlog.get_logger(__name__)


# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------


class HealthCheckConfig(BaseSettings):
    """Configuration loaded from environment variables."""

    model_config = SettingsConfigDict(env_prefix="MLOPS_")

    # Qdrant
    qdrant_url: str = "http://qdrant:6333"

    # OpenSearch
    opensearch_url: str = "http://opensearch:9200"
    opensearch_user: str = "admin"
    opensearch_password: str = "admin"

    # Valkey / Redis
    valkey_host: str = "valkey"
    valkey_port: int = 6379
    valkey_password: Optional[str] = None

    # RDS PostgreSQL
    rds_host: str = "localhost"
    rds_port: int = 5432
    rds_user: str = "postgres"
    rds_password: str = ""
    rds_dbname: str = "mlops"

    # vLLM
    vllm_endpoints: list[str] = Field(default_factory=lambda: ["http://vllm:8000"])

    # MLflow
    mlflow_url: str = "http://mlflow:5000"

    # KServe
    kserve_namespace: str = "default"
    kserve_kubeconfig: Optional[str] = None

    # LangFuse
    langfuse_url: str = "http://langfuse:3000"

    # General
    timeout_seconds: float = 10.0
    max_retries: int = 3


# ---------------------------------------------------------------------------
# Models
# ---------------------------------------------------------------------------


class ServiceStatus(BaseModel):
    """Status of a single service check."""

    name: str
    healthy: bool
    latency_ms: float
    error: Optional[str] = None
    checked_at: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))


class HealthReport(BaseModel):
    """Aggregated health report for all services."""

    services: list[ServiceStatus]
    overall_healthy: bool
    timestamp: datetime = Field(default_factory=lambda: datetime.now(timezone.utc))


# ---------------------------------------------------------------------------
# Health Checker
# ---------------------------------------------------------------------------


class ServiceHealthChecker:
    """Checks the health of all MLOps infrastructure services."""

    def __init__(self, config: HealthCheckConfig) -> None:
        self.config = config
        self._http_client = httpx.Client(timeout=config.timeout_seconds)

    def close(self) -> None:
        self._http_client.close()

    def __enter__(self) -> "ServiceHealthChecker":
        return self

    def __exit__(self, *_: object) -> None:
        self.close()

    # ------------------------------------------------------------------
    # Public API
    # ------------------------------------------------------------------

    def check_all(self, services_filter: Optional[list[str]] = None) -> HealthReport:
        """Run all health checks and return an aggregated report."""
        checkers: dict[str, callable] = {
            "qdrant": self.check_qdrant,
            "opensearch": self.check_opensearch,
            "valkey": self.check_valkey,
            "rds": self.check_rds,
            "vllm": lambda: self.check_vllm_endpoints(),
            "mlflow": self.check_mlflow,
            "kserve": lambda: self.check_kserve(),
            "langfuse": self.check_langfuse,
        }

        if services_filter:
            checkers = {k: v for k, v in checkers.items() if k in services_filter}

        statuses: list[ServiceStatus] = []
        for name, checker in checkers.items():
            logger.info("checking_service", service=name)
            try:
                result = checker()
                if isinstance(result, list):
                    statuses.extend(result)
                else:
                    statuses.append(result)
            except _HealthCheckError as hce:
                statuses.append(hce.status)
            except Exception as exc:
                logger.error("check_failed", service=name, error=str(exc))
                statuses.append(
                    ServiceStatus(
                        name=name,
                        healthy=False,
                        latency_ms=0.0,
                        error=f"{type(exc).__name__}: {exc}",
                    )
                )

        overall = all(s.healthy for s in statuses)
        report = HealthReport(services=statuses, overall_healthy=overall)
        logger.info(
            "health_check_complete",
            overall_healthy=overall,
            total=len(statuses),
            unhealthy=sum(1 for s in statuses if not s.healthy),
        )
        return report

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_qdrant(self) -> ServiceStatus:
        """Check Qdrant vector database health via HTTP."""
        start = time.perf_counter()
        try:
            resp = self._http_client.get(f"{self.config.qdrant_url}/healthz")
            latency = (time.perf_counter() - start) * 1000
            healthy = resp.status_code == 200
            return ServiceStatus(
                name="qdrant",
                healthy=healthy,
                latency_ms=latency,
                error=None if healthy else f"HTTP {resp.status_code}: {resp.text[:200]}",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("qdrant", latency, exc) from exc

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_opensearch(self) -> ServiceStatus:
        """Check OpenSearch cluster health."""
        start = time.perf_counter()
        try:
            resp = self._http_client.get(
                f"{self.config.opensearch_url}/_cluster/health",
                auth=(self.config.opensearch_user, self.config.opensearch_password),
            )
            latency = (time.perf_counter() - start) * 1000
            if resp.status_code != 200:
                return ServiceStatus(
                    name="opensearch",
                    healthy=False,
                    latency_ms=latency,
                    error=f"HTTP {resp.status_code}",
                )
            data = resp.json()
            status = data.get("status", "unknown")
            healthy = status in ("green", "yellow")
            return ServiceStatus(
                name="opensearch",
                healthy=healthy,
                latency_ms=latency,
                error=None if healthy else f"Cluster status: {status}",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("opensearch", latency, exc) from exc

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_valkey(self) -> ServiceStatus:
        """Check Valkey/Redis via PING command."""
        import redis

        start = time.perf_counter()
        try:
            client = redis.Redis(
                host=self.config.valkey_host,
                port=self.config.valkey_port,
                password=self.config.valkey_password,
                socket_timeout=self.config.timeout_seconds,
                socket_connect_timeout=self.config.timeout_seconds,
            )
            pong = client.ping()
            latency = (time.perf_counter() - start) * 1000
            client.close()
            return ServiceStatus(
                name="valkey",
                healthy=pong is True,
                latency_ms=latency,
                error=None if pong else "PING did not return True",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("valkey", latency, exc) from exc

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_rds(self) -> ServiceStatus:
        """Check RDS PostgreSQL connectivity."""
        import psycopg2

        start = time.perf_counter()
        try:
            conn = psycopg2.connect(
                host=self.config.rds_host,
                port=self.config.rds_port,
                user=self.config.rds_user,
                password=self.config.rds_password,
                dbname=self.config.rds_dbname,
                connect_timeout=int(self.config.timeout_seconds),
            )
            cur = conn.cursor()
            cur.execute("SELECT 1")
            cur.fetchone()
            cur.close()
            conn.close()
            latency = (time.perf_counter() - start) * 1000
            return ServiceStatus(name="rds_postgresql", healthy=True, latency_ms=latency)
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("rds_postgresql", latency, exc) from exc

    def check_vllm_endpoints(self) -> list[ServiceStatus]:
        """Check all configured vLLM model serving endpoints."""
        results: list[ServiceStatus] = []
        for endpoint in self.config.vllm_endpoints:
            try:
                results.append(self._check_single_vllm(endpoint))
            except _HealthCheckError as hce:
                results.append(hce.status)
            except Exception as exc:
                results.append(
                    ServiceStatus(
                        name=f"vllm:{endpoint}",
                        healthy=False,
                        latency_ms=0.0,
                        error=f"{type(exc).__name__}: {exc}",
                    )
                )
        return results

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def _check_single_vllm(self, endpoint: str) -> ServiceStatus:
        """Check a single vLLM endpoint."""
        name = f"vllm:{endpoint.rstrip('/').split('/')[-1] or endpoint}"
        start = time.perf_counter()
        try:
            resp = self._http_client.get(f"{endpoint}/health")
            latency = (time.perf_counter() - start) * 1000
            healthy = resp.status_code == 200
            return ServiceStatus(
                name=name,
                healthy=healthy,
                latency_ms=latency,
                error=None if healthy else f"HTTP {resp.status_code}",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error(name, latency, exc) from exc

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_mlflow(self) -> ServiceStatus:
        """Check MLflow tracking server health."""
        start = time.perf_counter()
        try:
            resp = self._http_client.get(f"{self.config.mlflow_url}/health")
            latency = (time.perf_counter() - start) * 1000
            healthy = resp.status_code == 200
            return ServiceStatus(
                name="mlflow",
                healthy=healthy,
                latency_ms=latency,
                error=None if healthy else f"HTTP {resp.status_code}: {resp.text[:200]}",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("mlflow", latency, exc) from exc

    def check_kserve(self) -> list[ServiceStatus]:
        """Check KServe InferenceServices ready status via Kubernetes API."""
        from kubernetes import client as k8s_client
        from kubernetes import config as k8s_config

        results: list[ServiceStatus] = []
        start = time.perf_counter()
        try:
            if self.config.kserve_kubeconfig:
                k8s_config.load_kube_config(config_file=self.config.kserve_kubeconfig)
            else:
                try:
                    k8s_config.load_incluster_config()
                except k8s_config.ConfigException:
                    k8s_config.load_kube_config()

            custom_api = k8s_client.CustomObjectsApi()
            isvc_list = custom_api.list_namespaced_custom_object(
                group="serving.kserve.io",
                version="v1beta1",
                namespace=self.config.kserve_namespace,
                plural="inferenceservices",
            )

            for item in isvc_list.get("items", []):
                svc_name = item["metadata"]["name"]
                conditions = item.get("status", {}).get("conditions", [])
                ready = any(
                    c.get("type") == "Ready" and c.get("status") == "True"
                    for c in conditions
                )
                latency = (time.perf_counter() - start) * 1000
                results.append(
                    ServiceStatus(
                        name=f"kserve:{svc_name}",
                        healthy=ready,
                        latency_ms=latency,
                        error=None if ready else "InferenceService not Ready",
                    )
                )

            if not results:
                latency = (time.perf_counter() - start) * 1000
                results.append(
                    ServiceStatus(
                        name="kserve",
                        healthy=True,
                        latency_ms=latency,
                        error="No InferenceServices found (may be expected)",
                    )
                )

        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            logger.warning("kserve_check_failed", error=str(exc))
            results.append(
                ServiceStatus(
                    name="kserve",
                    healthy=False,
                    latency_ms=latency,
                    error=f"{type(exc).__name__}: {exc}",
                )
            )

        return results

    @retry(
        stop=stop_after_attempt(3),
        wait=wait_exponential(multiplier=0.5, min=0.5, max=5),
        reraise=True,
    )
    def check_langfuse(self) -> ServiceStatus:
        """Check LangFuse health endpoint."""
        start = time.perf_counter()
        try:
            resp = self._http_client.get(f"{self.config.langfuse_url}/api/public/health")
            latency = (time.perf_counter() - start) * 1000
            healthy = resp.status_code == 200
            return ServiceStatus(
                name="langfuse",
                healthy=healthy,
                latency_ms=latency,
                error=None if healthy else f"HTTP {resp.status_code}: {resp.text[:200]}",
            )
        except Exception as exc:
            latency = (time.perf_counter() - start) * 1000
            raise _wrap_check_error("langfuse", latency, exc) from exc


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------


class _HealthCheckError(Exception):
    """Wraps a failed check so retry logic can propagate the ServiceStatus."""

    def __init__(self, status: ServiceStatus) -> None:
        self.status = status
        super().__init__(status.error)


def _wrap_check_error(name: str, latency_ms: float, exc: Exception) -> _HealthCheckError:
    """Create a HealthCheckError from a raw exception."""
    status = ServiceStatus(
        name=name,
        healthy=False,
        latency_ms=latency_ms,
        error=f"{type(exc).__name__}: {exc}",
    )
    return _HealthCheckError(status)


# ---------------------------------------------------------------------------
# Output Formatters
# ---------------------------------------------------------------------------


def _format_json(report: HealthReport) -> str:
    """Format the report as JSON."""
    return report.model_dump_json(indent=2)


def _format_table(report: HealthReport) -> str:
    """Format the report as a human-readable table."""
    lines: list[str] = []
    header = f"{'Service':<30} {'Status':<10} {'Latency (ms)':<15} {'Error'}"
    lines.append(header)
    lines.append("-" * max(len(header), 80))

    for svc in report.services:
        status_str = "OK" if svc.healthy else "FAIL"
        error_str = svc.error or ""
        lines.append(
            f"{svc.name:<30} {status_str:<10} {svc.latency_ms:<15.1f} {error_str}"
        )

    lines.append("-" * max(len(header), 80))
    overall = "HEALTHY" if report.overall_healthy else "UNHEALTHY"
    lines.append(f"Overall: {overall} | Checked at: {report.timestamp.isoformat()}")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# CLI Entry Point
# ---------------------------------------------------------------------------


def main() -> None:
    """Main entry point with CLI argument parsing."""
    structlog.configure(
        processors=[
            structlog.contextvars.merge_contextvars,
            structlog.processors.add_log_level,
            structlog.processors.TimeStamper(fmt="iso"),
            (
                structlog.dev.ConsoleRenderer()
                if sys.stderr.isatty()
                else structlog.processors.JSONRenderer()
            ),
        ],
        logger_factory=structlog.PrintLoggerFactory(file=sys.stderr),
    )

    parser = argparse.ArgumentParser(
        description="MLOps Infrastructure Health Check",
        formatter_class=argparse.RawDescriptionHelpFormatter,
    )
    parser.add_argument(
        "--format",
        choices=["json", "table"],
        default="table",
        help="Output format (default: table)",
    )
    parser.add_argument(
        "--services",
        nargs="+",
        choices=[
            "qdrant",
            "opensearch",
            "valkey",
            "rds",
            "vllm",
            "mlflow",
            "kserve",
            "langfuse",
        ],
        help="Only check specific services",
    )
    args = parser.parse_args()

    config = HealthCheckConfig()

    with ServiceHealthChecker(config) as checker:
        report = checker.check_all(services_filter=args.services)

    if args.format == "json":
        output = _format_json(report)
    else:
        output = _format_table(report)

    print(output)
    sys.exit(0 if report.overall_healthy else 1)


if __name__ == "__main__":
    main()
