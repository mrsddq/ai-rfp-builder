"""Validate that Qdrant has data loaded.

Queries the Qdrant HTTP API for one or all collections and reports each
collection's points_count and vectors_count. Intended to confirm that an
ingestion/injection job actually wrote data into Qdrant (e.g. after a
seeding job runs) rather than silently no-op'ing.

Only counts, names, and status are ever printed - never vector or payload
content, since payloads may contain application data.

Exit codes:
    0 - at least one checked collection has points_count > 0
    1 - all checked collections are empty, no collections exist, or the
        Qdrant instance could not be reached
"""

from __future__ import annotations

import argparse
import os
import sys

import httpx
import structlog

logger = structlog.get_logger(__name__)

DEFAULT_QDRANT_URL = "http://localhost:6333"
TIMEOUT_SECONDS = 10.0


def get_qdrant_url() -> str:
    """Read the Qdrant base URL from the QDRANT_URL env var."""
    return os.environ.get("QDRANT_URL", DEFAULT_QDRANT_URL)


def list_collections(client: httpx.Client, base_url: str) -> list[str]:
    """Return the names of all collections in the Qdrant instance."""
    resp = client.get(f"{base_url}/collections")
    resp.raise_for_status()
    return [c["name"] for c in resp.json()["result"]["collections"]]


def get_collection_counts(
    client: httpx.Client, base_url: str, name: str
) -> tuple[int, int | None]:
    """Return (points_count, vectors_count) for a single collection."""
    resp = client.get(f"{base_url}/collections/{name}")
    resp.raise_for_status()
    result = resp.json()["result"]
    points_count: int = result.get("points_count") or 0
    vectors_count: int | None = result.get("vectors_count")
    return points_count, vectors_count


def print_summary(rows: list[tuple[str, int, int | None]]) -> None:
    """Print a summary table of collection, points_count, vectors_count, status."""
    header = f"{'Collection':<30} {'Points':<12} {'Vectors':<12} {'Status'}"
    print(header)
    print("-" * max(len(header), 70))
    for name, points_count, vectors_count in rows:
        status = "OK" if points_count > 0 else "EMPTY/NO-DATA"
        vectors_str = str(vectors_count) if vectors_count is not None else "-"
        print(f"{name:<30} {points_count:<12} {vectors_str:<12} {status}")
    print("-" * max(len(header), 70))


def main() -> None:
    """CLI entry point: check Qdrant collection(s) for loaded data."""
    parser = argparse.ArgumentParser(
        description="Validate whether Qdrant has data loaded (points_count > 0)."
    )
    parser.add_argument(
        "--collection", help="Check only this collection instead of all collections"
    )
    args = parser.parse_args()

    base_url = get_qdrant_url()
    rows: list[tuple[str, int, int | None]] = []

    with httpx.Client(timeout=TIMEOUT_SECONDS) as client:
        try:
            names = [args.collection] if args.collection else list_collections(client, base_url)
        except httpx.HTTPError as exc:
            logger.error("qdrant_unreachable", url=base_url, err=str(exc))
            sys.exit(1)

        if not names:
            logger.warning("no_collections_found", url=base_url)
            sys.exit(1)

        for name in names:
            try:
                points_count, vectors_count = get_collection_counts(client, base_url, name)
            except httpx.HTTPStatusError as exc:
                if exc.response.status_code == 404:
                    logger.error("collection_not_found", collection=name)
                else:
                    logger.error("collection_check_failed", collection=name, err=str(exc))
                continue
            except httpx.HTTPError as exc:
                logger.error("collection_check_failed", collection=name, err=str(exc))
                continue
            rows.append((name, points_count, vectors_count))

    print_summary(rows)
    sys.exit(0 if any(points_count > 0 for _, points_count, _ in rows) else 1)


if __name__ == "__main__":
    main()
