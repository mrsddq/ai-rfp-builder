"""Celery app configuration for async task processing."""

from __future__ import annotations

from celery import Celery

from app.core.config import get_settings

settings = get_settings()

celery_app = Celery(
    "rfp_tool",
    broker=settings.celery_broker_url,
    # No result backend - we store results in ExtractionJob table instead
)

celery_app.conf.update(
    task_serializer="json",
    accept_content=["json"],
    timezone="UTC",
    task_track_started=True,
    task_time_limit=30 * 60,  # 30 minutes hard limit
    task_soft_time_limit=25 * 60,  # 25 minutes soft limit
)

# Explicitly import tasks so they get registered on app startup
# noinspection PyUnresolvedReference
from app.services import celery_tasks  # noqa: E402, F401
