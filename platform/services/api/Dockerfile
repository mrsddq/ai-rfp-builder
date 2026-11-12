FROM python:3.12-slim

WORKDIR /app

# Install system dependencies
RUN apt-get update && apt-get install -y --no-install-recommends \
    postgresql-client \
    && rm -rf /var/lib/apt/lists/*

# Copy pyproject.toml and install dependencies
COPY pyproject.toml .
RUN pip install --no-cache-dir -e .

# Copy application code
COPY . .

# Create entrypoint script that waits for DB before running migrations
RUN echo '#!/bin/bash\nset -e\necho "Waiting for database..."\nfor i in {1..30}; do\n  if pg_isready -h $DB_HOST -U $DB_USER -d $DB_NAME 2>/dev/null; then\n    echo "Database is ready!"\n    alembic upgrade head\n    break\n  fi\n  echo "Database not ready yet, waiting..."\n  sleep 2\ndone\nexec "$@"' > /app/entrypoint.sh && chmod +x /app/entrypoint.sh

# Default command: run the FastAPI app
# Override with 'celery -A app.services.celery_app worker --loglevel=info' for Celery worker
ENTRYPOINT ["/app/entrypoint.sh"]
CMD ["uvicorn", "app.main:app", "--host", "0.0.0.0", "--port", "8000"]
