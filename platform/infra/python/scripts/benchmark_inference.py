#!/usr/bin/env python3
"""
vLLM Inference Benchmarking Script

Production-quality benchmarking tool for vLLM OpenAI-compatible API endpoints.
Measures latency (P50/P95/P99), throughput (tokens/s, requests/s), and
time-to-first-token (TTFT) for streaming inference.

Usage:
    python benchmark_inference.py \
        --endpoint http://localhost:8000 \
        --model "meta-llama/Llama-3-8B-Instruct" \
        --concurrency 16 \
        --num-requests 200 \
        --max-tokens 256
"""

from __future__ import annotations

import argparse
import asyncio
import json
import sys
import time
from pathlib import Path
from typing import Optional

import httpx
import numpy as np
import structlog
from pydantic import BaseModel, Field

logger = structlog.get_logger(__name__)


# ---------------------------------------------------------------------------
# Pydantic models for results
# ---------------------------------------------------------------------------


class LatencyMetrics(BaseModel):
    """Latency statistics across all requests."""

    p50_ms: float = Field(description="50th percentile latency in milliseconds")
    p95_ms: float = Field(description="95th percentile latency in milliseconds")
    p99_ms: float = Field(description="99th percentile latency in milliseconds")
    mean_ms: float = Field(description="Mean latency in milliseconds")
    std_ms: float = Field(description="Standard deviation of latency in milliseconds")
    min_ms: float = Field(description="Minimum latency in milliseconds")
    max_ms: float = Field(description="Maximum latency in milliseconds")
    samples: int = Field(description="Number of successful samples")


class ThroughputMetrics(BaseModel):
    """Throughput statistics."""

    requests_per_second: float = Field(description="Completed requests per second")
    tokens_per_second: float = Field(description="Total output tokens per second")
    input_tokens_per_second: float = Field(description="Total input tokens per second")
    total_tokens_generated: int = Field(description="Total output tokens across all requests")
    total_input_tokens: int = Field(description="Total input tokens across all requests")
    total_duration_s: float = Field(description="Total wall-clock duration in seconds")
    successful_requests: int = Field(description="Number of successful requests")
    failed_requests: int = Field(description="Number of failed requests")
    concurrency: int = Field(description="Concurrency level used")


class StreamingMetrics(BaseModel):
    """Time-to-first-token and streaming statistics."""

    ttft_p50_ms: float = Field(description="50th percentile TTFT in milliseconds")
    ttft_p95_ms: float = Field(description="95th percentile TTFT in milliseconds")
    ttft_p99_ms: float = Field(description="99th percentile TTFT in milliseconds")
    ttft_mean_ms: float = Field(description="Mean TTFT in milliseconds")
    ttft_std_ms: float = Field(description="Standard deviation of TTFT in milliseconds")
    ttft_min_ms: float = Field(description="Minimum TTFT in milliseconds")
    ttft_max_ms: float = Field(description="Maximum TTFT in milliseconds")
    inter_token_latency_mean_ms: float = Field(
        description="Mean inter-token latency in milliseconds"
    )
    inter_token_latency_p95_ms: float = Field(
        description="95th percentile inter-token latency in milliseconds"
    )
    samples: int = Field(description="Number of successful streaming samples")


class BenchmarkResult(BaseModel):
    """Complete benchmark result containing all metrics."""

    endpoint_url: str = Field(description="Target endpoint URL")
    model_name: str = Field(description="Model being benchmarked")
    mode: str = Field(description="API mode: 'completion' or 'chat_completion'")
    timestamp: str = Field(description="ISO format timestamp of benchmark run")
    config: dict = Field(description="Benchmark configuration parameters")
    latency: Optional[LatencyMetrics] = Field(default=None, description="Latency metrics")
    throughput: Optional[ThroughputMetrics] = Field(
        default=None, description="Throughput metrics"
    )
    streaming: Optional[StreamingMetrics] = Field(
        default=None, description="Streaming/TTFT metrics"
    )
    errors: list[str] = Field(default_factory=list, description="Any errors encountered")


# ---------------------------------------------------------------------------
# Prompt generation
# ---------------------------------------------------------------------------

SYNTHETIC_PROMPTS = [
    "Explain the theory of general relativity in simple terms.",
    "Write a Python function to compute the Fibonacci sequence using dynamic programming.",
    "Summarize the key principles of distributed systems design.",
    "What are the main differences between TCP and UDP protocols?",
    "Describe the process of photosynthesis step by step.",
    "Write a SQL query to find the top 10 customers by revenue.",
    "Explain how transformers work in natural language processing.",
    "What is the CAP theorem and why does it matter for databases?",
    "Describe the SOLID principles of object-oriented design.",
    "How does garbage collection work in modern programming languages?",
    "Explain the concept of eventual consistency in distributed databases.",
    "Write a brief overview of microservices architecture patterns.",
    "What are the key differences between REST and GraphQL APIs?",
    "Describe how a neural network learns through backpropagation.",
    "Explain the concept of containerization and its benefits.",
    "What is the difference between horizontal and vertical scaling?",
    "Describe the MapReduce programming model.",
    "Explain how public key cryptography works.",
    "What are the main types of load balancing algorithms?",
    "Describe the concept of immutable infrastructure.",
]


def load_prompts(
    prompt_file: Optional[str], num_prompts: int
) -> list[str]:
    """Load prompts from file or generate synthetic ones.

    Args:
        prompt_file: Path to a file with one prompt per line (or JSON array).
        num_prompts: Number of prompts needed.

    Returns:
        List of prompt strings.
    """
    if prompt_file:
        path = Path(prompt_file)
        if not path.exists():
            raise FileNotFoundError(f"Prompt file not found: {prompt_file}")

        content = path.read_text(encoding="utf-8").strip()

        # Try JSON array first
        if content.startswith("["):
            prompts = json.loads(content)
            if not isinstance(prompts, list):
                raise ValueError("JSON prompt file must contain an array of strings")
        else:
            # One prompt per line
            prompts = [line.strip() for line in content.splitlines() if line.strip()]

        if not prompts:
            raise ValueError("Prompt file is empty")

        logger.info("loaded_prompts_from_file", path=str(path), count=len(prompts))
    else:
        prompts = SYNTHETIC_PROMPTS
        logger.info("using_synthetic_prompts", count=len(prompts))

    # Cycle prompts to fill num_prompts
    if len(prompts) < num_prompts:
        repeats = (num_prompts // len(prompts)) + 1
        prompts = (prompts * repeats)[:num_prompts]
    else:
        prompts = prompts[:num_prompts]

    return prompts


# ---------------------------------------------------------------------------
# Benchmark class
# ---------------------------------------------------------------------------


class InferenceBenchmark:
    """Benchmarks a vLLM OpenAI-compatible inference endpoint.

    Supports both /v1/completions and /v1/chat/completions endpoints.
    """

    def __init__(
        self,
        endpoint_url: str,
        model_name: str,
        concurrency: int = 8,
        num_requests: int = 100,
        max_tokens: int = 256,
        warm_up_rounds: int = 3,
        mode: str = "chat_completion",
        timeout: float = 120.0,
    ) -> None:
        """Initialize the benchmark.

        Args:
            endpoint_url: Base URL of the vLLM server (e.g. http://localhost:8000).
            model_name: Model identifier to use in requests.
            concurrency: Maximum number of concurrent requests.
            num_requests: Total number of requests to issue per test.
            max_tokens: Maximum output tokens per request.
            warm_up_rounds: Number of warm-up requests before measurement.
            mode: API mode - 'completion' or 'chat_completion'.
            timeout: Request timeout in seconds.
        """
        self.endpoint_url = endpoint_url.rstrip("/")
        self.model_name = model_name
        self.concurrency = concurrency
        self.num_requests = num_requests
        self.max_tokens = max_tokens
        self.warm_up_rounds = warm_up_rounds
        self.mode = mode
        self.timeout = timeout

        if mode == "chat_completion":
            self.api_path = "/v1/chat/completions"
        elif mode == "completion":
            self.api_path = "/v1/completions"
        else:
            raise ValueError(f"Unsupported mode: {mode}. Use 'completion' or 'chat_completion'.")

        self._log = logger.bind(
            endpoint=self.endpoint_url,
            model=self.model_name,
            concurrency=self.concurrency,
        )

    def _build_request_body(self, prompt: str, stream: bool = False) -> dict:
        """Build the request payload based on mode."""
        body: dict = {
            "model": self.model_name,
            "max_tokens": self.max_tokens,
            "stream": stream,
        }

        if self.mode == "chat_completion":
            body["messages"] = [{"role": "user", "content": prompt}]
        else:
            body["prompt"] = prompt

        return body

    async def _warm_up(self, client: httpx.AsyncClient, prompts: list[str]) -> None:
        """Run warm-up requests to prime the engine."""
        self._log.info("warm_up_start", rounds=self.warm_up_rounds)
        for i in range(self.warm_up_rounds):
            prompt = prompts[i % len(prompts)]
            body = self._build_request_body(prompt)
            try:
                resp = await client.post(
                    f"{self.endpoint_url}{self.api_path}",
                    json=body,
                    timeout=self.timeout,
                )
                resp.raise_for_status()
            except Exception as e:
                self._log.warning("warm_up_request_failed", round=i, error=str(e))
        self._log.info("warm_up_complete")

    async def _single_request(
        self, client: httpx.AsyncClient, prompt: str, semaphore: asyncio.Semaphore
    ) -> dict:
        """Issue a single non-streaming request and measure latency.

        Returns:
            Dict with 'latency_ms', 'output_tokens', 'input_tokens', 'error'.
        """
        async with semaphore:
            body = self._build_request_body(prompt, stream=False)
            start = time.perf_counter()
            try:
                resp = await client.post(
                    f"{self.endpoint_url}{self.api_path}",
                    json=body,
                    timeout=self.timeout,
                )
                elapsed_ms = (time.perf_counter() - start) * 1000.0
                resp.raise_for_status()
                data = resp.json()

                usage = data.get("usage", {})
                output_tokens = usage.get("completion_tokens", 0)
                input_tokens = usage.get("prompt_tokens", 0)

                return {
                    "latency_ms": elapsed_ms,
                    "output_tokens": output_tokens,
                    "input_tokens": input_tokens,
                    "error": None,
                }
            except Exception as e:
                elapsed_ms = (time.perf_counter() - start) * 1000.0
                return {
                    "latency_ms": elapsed_ms,
                    "output_tokens": 0,
                    "input_tokens": 0,
                    "error": str(e),
                }

    async def _single_streaming_request(
        self, client: httpx.AsyncClient, prompt: str, semaphore: asyncio.Semaphore
    ) -> dict:
        """Issue a single streaming request and measure TTFT and inter-token latency.

        Returns:
            Dict with 'ttft_ms', 'inter_token_latencies_ms', 'total_tokens', 'error'.
        """
        async with semaphore:
            body = self._build_request_body(prompt, stream=True)
            start = time.perf_counter()
            ttft_ms: Optional[float] = None
            inter_token_times: list[float] = []
            last_token_time = start
            total_tokens = 0

            try:
                async with client.stream(
                    "POST",
                    f"{self.endpoint_url}{self.api_path}",
                    json=body,
                    timeout=self.timeout,
                ) as resp:
                    resp.raise_for_status()
                    async for line in resp.aiter_lines():
                        if not line.startswith("data: "):
                            continue
                        data_str = line[6:].strip()
                        if data_str == "[DONE]":
                            break

                        now = time.perf_counter()

                        try:
                            chunk = json.loads(data_str)
                        except json.JSONDecodeError:
                            continue

                        # Extract token content
                        choices = chunk.get("choices", [])
                        if not choices:
                            continue

                        delta = choices[0].get("delta", {}) if self.mode == "chat_completion" else {}
                        text = (
                            delta.get("content", "")
                            if self.mode == "chat_completion"
                            else choices[0].get("text", "")
                        )

                        if text:
                            total_tokens += 1
                            if ttft_ms is None:
                                ttft_ms = (now - start) * 1000.0
                            else:
                                inter_token_times.append((now - last_token_time) * 1000.0)
                            last_token_time = now

                return {
                    "ttft_ms": ttft_ms,
                    "inter_token_latencies_ms": inter_token_times,
                    "total_tokens": total_tokens,
                    "error": None,
                }
            except Exception as e:
                return {
                    "ttft_ms": None,
                    "inter_token_latencies_ms": [],
                    "total_tokens": 0,
                    "error": str(e),
                }

    async def run_latency_test(self, prompts: list[str]) -> LatencyMetrics:
        """Run latency benchmark: sequential requests to measure per-request latency.

        Args:
            prompts: List of prompts to use.

        Returns:
            LatencyMetrics with percentile statistics.
        """
        self._log.info("latency_test_start", num_requests=len(prompts))
        semaphore = asyncio.Semaphore(1)  # Sequential for latency measurement

        async with httpx.AsyncClient() as client:
            await self._warm_up(client, prompts)

            tasks = [
                self._single_request(client, prompt, semaphore)
                for prompt in prompts
            ]
            results = await asyncio.gather(*tasks)

        latencies = [r["latency_ms"] for r in results if r["error"] is None]

        if not latencies:
            raise RuntimeError("All latency test requests failed")

        failed = sum(1 for r in results if r["error"] is not None)
        if failed > 0:
            self._log.warning("latency_test_failures", failed=failed, total=len(results))

        arr = np.array(latencies)
        metrics = LatencyMetrics(
            p50_ms=float(np.percentile(arr, 50)),
            p95_ms=float(np.percentile(arr, 95)),
            p99_ms=float(np.percentile(arr, 99)),
            mean_ms=float(np.mean(arr)),
            std_ms=float(np.std(arr)),
            min_ms=float(np.min(arr)),
            max_ms=float(np.max(arr)),
            samples=len(latencies),
        )
        self._log.info(
            "latency_test_complete",
            p50=f"{metrics.p50_ms:.1f}ms",
            p95=f"{metrics.p95_ms:.1f}ms",
            p99=f"{metrics.p99_ms:.1f}ms",
        )
        return metrics

    async def run_throughput_test(
        self, prompts: list[str], concurrency: Optional[int] = None
    ) -> ThroughputMetrics:
        """Run throughput benchmark: concurrent requests to measure tokens/second.

        Args:
            prompts: List of prompts to use.
            concurrency: Override concurrency level (defaults to self.concurrency).

        Returns:
            ThroughputMetrics with throughput statistics.
        """
        concurrency = concurrency or self.concurrency
        self._log.info(
            "throughput_test_start",
            num_requests=len(prompts),
            concurrency=concurrency,
        )
        semaphore = asyncio.Semaphore(concurrency)

        async with httpx.AsyncClient() as client:
            await self._warm_up(client, prompts)

            wall_start = time.perf_counter()
            tasks = [
                self._single_request(client, prompt, semaphore)
                for prompt in prompts
            ]
            results = await asyncio.gather(*tasks)
            wall_duration = time.perf_counter() - wall_start

        successful = [r for r in results if r["error"] is None]
        failed = [r for r in results if r["error"] is not None]

        total_output_tokens = sum(r["output_tokens"] for r in successful)
        total_input_tokens = sum(r["input_tokens"] for r in successful)

        metrics = ThroughputMetrics(
            requests_per_second=len(successful) / wall_duration if wall_duration > 0 else 0.0,
            tokens_per_second=total_output_tokens / wall_duration if wall_duration > 0 else 0.0,
            input_tokens_per_second=total_input_tokens / wall_duration if wall_duration > 0 else 0.0,
            total_tokens_generated=total_output_tokens,
            total_input_tokens=total_input_tokens,
            total_duration_s=wall_duration,
            successful_requests=len(successful),
            failed_requests=len(failed),
            concurrency=concurrency,
        )

        if failed:
            self._log.warning("throughput_test_failures", failed=len(failed))
            for r in failed[:5]:
                self._log.debug("throughput_failure_detail", error=r["error"])

        self._log.info(
            "throughput_test_complete",
            rps=f"{metrics.requests_per_second:.2f}",
            tps=f"{metrics.tokens_per_second:.1f}",
            duration=f"{wall_duration:.2f}s",
        )
        return metrics

    async def run_streaming_test(self, prompts: list[str]) -> StreamingMetrics:
        """Run streaming benchmark: measure TTFT and inter-token latency.

        Args:
            prompts: List of prompts to use.

        Returns:
            StreamingMetrics with TTFT and inter-token statistics.
        """
        self._log.info("streaming_test_start", num_requests=len(prompts))
        semaphore = asyncio.Semaphore(self.concurrency)

        async with httpx.AsyncClient() as client:
            await self._warm_up(client, prompts)

            tasks = [
                self._single_streaming_request(client, prompt, semaphore)
                for prompt in prompts
            ]
            results = await asyncio.gather(*tasks)

        successful = [r for r in results if r["error"] is None and r["ttft_ms"] is not None]

        if not successful:
            raise RuntimeError("All streaming test requests failed")

        failed = len(results) - len(successful)
        if failed > 0:
            self._log.warning("streaming_test_failures", failed=failed, total=len(results))

        ttfts = np.array([r["ttft_ms"] for r in successful])

        # Flatten all inter-token latencies
        all_itl: list[float] = []
        for r in successful:
            all_itl.extend(r["inter_token_latencies_ms"])

        itl_arr = np.array(all_itl) if all_itl else np.array([0.0])

        metrics = StreamingMetrics(
            ttft_p50_ms=float(np.percentile(ttfts, 50)),
            ttft_p95_ms=float(np.percentile(ttfts, 95)),
            ttft_p99_ms=float(np.percentile(ttfts, 99)),
            ttft_mean_ms=float(np.mean(ttfts)),
            ttft_std_ms=float(np.std(ttfts)),
            ttft_min_ms=float(np.min(ttfts)),
            ttft_max_ms=float(np.max(ttfts)),
            inter_token_latency_mean_ms=float(np.mean(itl_arr)),
            inter_token_latency_p95_ms=float(np.percentile(itl_arr, 95)),
            samples=len(successful),
        )

        self._log.info(
            "streaming_test_complete",
            ttft_p50=f"{metrics.ttft_p50_ms:.1f}ms",
            ttft_p95=f"{metrics.ttft_p95_ms:.1f}ms",
            itl_mean=f"{metrics.inter_token_latency_mean_ms:.1f}ms",
        )
        return metrics

    async def run_benchmark(self) -> BenchmarkResult:
        """Run the full benchmark suite: latency, throughput, and streaming.

        Returns:
            BenchmarkResult containing all metrics.
        """
        from datetime import datetime, timezone

        self._log.info(
            "benchmark_start",
            num_requests=self.num_requests,
            max_tokens=self.max_tokens,
            mode=self.mode,
        )

        result = BenchmarkResult(
            endpoint_url=self.endpoint_url,
            model_name=self.model_name,
            mode=self.mode,
            timestamp=datetime.now(timezone.utc).isoformat(),
            config={
                "concurrency": self.concurrency,
                "num_requests": self.num_requests,
                "max_tokens": self.max_tokens,
                "warm_up_rounds": self.warm_up_rounds,
                "timeout": self.timeout,
            },
        )

        prompts = load_prompts(None, self.num_requests)

        # Latency test (sequential)
        try:
            latency_prompts = prompts[: min(self.num_requests, 50)]
            result.latency = await self.run_latency_test(latency_prompts)
        except Exception as e:
            self._log.error("latency_test_error", error=str(e))
            result.errors.append(f"Latency test failed: {e}")

        # Throughput test (concurrent)
        try:
            result.throughput = await self.run_throughput_test(prompts, self.concurrency)
        except Exception as e:
            self._log.error("throughput_test_error", error=str(e))
            result.errors.append(f"Throughput test failed: {e}")

        # Streaming test (TTFT)
        try:
            streaming_prompts = prompts[: min(self.num_requests, 50)]
            result.streaming = await self.run_streaming_test(streaming_prompts)
        except Exception as e:
            self._log.error("streaming_test_error", error=str(e))
            result.errors.append(f"Streaming test failed: {e}")

        self._log.info("benchmark_complete", errors=len(result.errors))
        return result


# ---------------------------------------------------------------------------
# CLI
# ---------------------------------------------------------------------------


def parse_args(argv: Optional[list[str]] = None) -> argparse.Namespace:
    """Parse command-line arguments."""
    parser = argparse.ArgumentParser(
        description="Benchmark vLLM inference endpoint (OpenAI-compatible API)",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
Examples:
  # Basic benchmark with defaults
  python benchmark_inference.py --endpoint http://localhost:8000 --model llama-3-8b

  # High-concurrency throughput test
  python benchmark_inference.py \\
      --endpoint http://localhost:8000 \\
      --model llama-3-8b \\
      --concurrency 32 \\
      --num-requests 500

  # Use custom prompts from file
  python benchmark_inference.py \\
      --endpoint http://localhost:8000 \\
      --model llama-3-8b \\
      --prompt-file prompts.jsonl \\
      --output results.json
        """,
    )

    parser.add_argument(
        "--endpoint",
        type=str,
        required=True,
        help="Base URL of the vLLM server (e.g. http://localhost:8000)",
    )
    parser.add_argument(
        "--model",
        type=str,
        required=True,
        help="Model name/identifier to benchmark",
    )
    parser.add_argument(
        "--concurrency",
        type=int,
        default=8,
        help="Maximum number of concurrent requests (default: 8)",
    )
    parser.add_argument(
        "--num-requests",
        type=int,
        default=100,
        help="Total number of requests per test (default: 100)",
    )
    parser.add_argument(
        "--max-tokens",
        type=int,
        default=256,
        help="Maximum output tokens per request (default: 256)",
    )
    parser.add_argument(
        "--warm-up",
        type=int,
        default=3,
        help="Number of warm-up requests before measurement (default: 3)",
    )
    parser.add_argument(
        "--mode",
        type=str,
        choices=["completion", "chat_completion"],
        default="chat_completion",
        help="API mode: 'completion' or 'chat_completion' (default: chat_completion)",
    )
    parser.add_argument(
        "--prompt-file",
        type=str,
        default=None,
        help="Path to prompts file (one per line, or JSON array). Uses synthetic prompts if not provided.",
    )
    parser.add_argument(
        "--output",
        type=str,
        default=None,
        help="Output file path for JSON report. Prints to stdout if not specified.",
    )
    parser.add_argument(
        "--timeout",
        type=float,
        default=120.0,
        help="Request timeout in seconds (default: 120)",
    )
    parser.add_argument(
        "--tests",
        type=str,
        nargs="+",
        choices=["latency", "throughput", "streaming", "all"],
        default=["all"],
        help="Which tests to run (default: all)",
    )
    parser.add_argument(
        "--json-logs",
        action="store_true",
        default=False,
        help="Output structured JSON logs instead of human-readable",
    )

    return parser.parse_args(argv)


def configure_logging(json_output: bool = False) -> None:
    """Configure structlog for the benchmark run."""
    processors: list = [
        structlog.contextvars.merge_contextvars,
        structlog.processors.add_log_level,
        structlog.processors.TimeStamper(fmt="iso"),
    ]

    if json_output:
        processors.append(structlog.processors.JSONRenderer())
    else:
        processors.append(structlog.dev.ConsoleRenderer())

    structlog.configure(
        processors=processors,
        wrapper_class=structlog.make_filtering_bound_logger(0),
        context_class=dict,
        logger_factory=structlog.PrintLoggerFactory(),
        cache_logger_on_first_use=True,
    )


async def run_selective_benchmark(
    benchmark: InferenceBenchmark,
    prompts: list[str],
    tests: list[str],
) -> BenchmarkResult:
    """Run only the selected tests.

    Args:
        benchmark: Configured InferenceBenchmark instance.
        prompts: Prompts to use.
        tests: List of test names to run.

    Returns:
        BenchmarkResult with only the selected metrics populated.
    """
    from datetime import datetime, timezone

    run_all = "all" in tests
    result = BenchmarkResult(
        endpoint_url=benchmark.endpoint_url,
        model_name=benchmark.model_name,
        mode=benchmark.mode,
        timestamp=datetime.now(timezone.utc).isoformat(),
        config={
            "concurrency": benchmark.concurrency,
            "num_requests": benchmark.num_requests,
            "max_tokens": benchmark.max_tokens,
            "warm_up_rounds": benchmark.warm_up_rounds,
            "timeout": benchmark.timeout,
            "tests": tests,
        },
    )

    if run_all or "latency" in tests:
        try:
            latency_prompts = prompts[: min(len(prompts), 50)]
            result.latency = await benchmark.run_latency_test(latency_prompts)
        except Exception as e:
            logger.error("latency_test_error", error=str(e))
            result.errors.append(f"Latency test failed: {e}")

    if run_all or "throughput" in tests:
        try:
            result.throughput = await benchmark.run_throughput_test(
                prompts, benchmark.concurrency
            )
        except Exception as e:
            logger.error("throughput_test_error", error=str(e))
            result.errors.append(f"Throughput test failed: {e}")

    if run_all or "streaming" in tests:
        try:
            streaming_prompts = prompts[: min(len(prompts), 50)]
            result.streaming = await benchmark.run_streaming_test(streaming_prompts)
        except Exception as e:
            logger.error("streaming_test_error", error=str(e))
            result.errors.append(f"Streaming test failed: {e}")

    return result


def main(argv: Optional[list[str]] = None) -> None:
    """CLI entry point for the benchmark tool."""
    args = parse_args(argv)
    configure_logging(json_output=args.json_logs)

    logger.info(
        "benchmark_config",
        endpoint=args.endpoint,
        model=args.model,
        concurrency=args.concurrency,
        num_requests=args.num_requests,
        max_tokens=args.max_tokens,
        mode=args.mode,
    )

    # Load prompts
    prompts = load_prompts(args.prompt_file, args.num_requests)

    # Create benchmark instance
    benchmark = InferenceBenchmark(
        endpoint_url=args.endpoint,
        model_name=args.model,
        concurrency=args.concurrency,
        num_requests=args.num_requests,
        max_tokens=args.max_tokens,
        warm_up_rounds=args.warm_up,
        mode=args.mode,
        timeout=args.timeout,
    )

    # Run benchmark
    result = asyncio.run(run_selective_benchmark(benchmark, prompts, args.tests))

    # Output results
    report = result.model_dump(exclude_none=True)
    report_json = json.dumps(report, indent=2)

    if args.output:
        output_path = Path(args.output)
        output_path.parent.mkdir(parents=True, exist_ok=True)
        output_path.write_text(report_json, encoding="utf-8")
        logger.info("report_saved", path=str(output_path))
    else:
        print("\n" + "=" * 60)
        print("BENCHMARK RESULTS")
        print("=" * 60)
        print(report_json)

    # Print summary to stderr
    print("\n--- Summary ---", file=sys.stderr)
    if result.latency:
        print(
            f"Latency: P50={result.latency.p50_ms:.1f}ms "
            f"P95={result.latency.p95_ms:.1f}ms "
            f"P99={result.latency.p99_ms:.1f}ms",
            file=sys.stderr,
        )
    if result.throughput:
        print(
            f"Throughput: {result.throughput.requests_per_second:.2f} req/s, "
            f"{result.throughput.tokens_per_second:.1f} tokens/s "
            f"(concurrency={result.throughput.concurrency})",
            file=sys.stderr,
        )
    if result.streaming:
        print(
            f"TTFT: P50={result.streaming.ttft_p50_ms:.1f}ms "
            f"P95={result.streaming.ttft_p95_ms:.1f}ms "
            f"ITL mean={result.streaming.inter_token_latency_mean_ms:.1f}ms",
            file=sys.stderr,
        )
    if result.errors:
        print(f"Errors: {len(result.errors)}", file=sys.stderr)
        for err in result.errors:
            print(f"  - {err}", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
