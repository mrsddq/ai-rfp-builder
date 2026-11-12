# RFP Platform

Backend for an 8-step procurement (RFP/tender) drafting platform for Indian government buyers.

## Quick Start (Local Development)

### Prerequisites
- Python 3.12+
- PostgreSQL 16
- Docker Compose (optional, for database)

### Setup

1. **Clone and install**
   ```bash
   git clone <repo>
   cd rfp_tool
   python -m venv .venv
   source .venv/bin/activate
   pip install -e .
   ```

2. **Start all services with Docker Compose** (option A — simplest)
   ```bash
   docker-compose up
   ```
   This starts: PostgreSQL, LocalStack S3, and FastAPI app.
   Server runs at `http://localhost:8000`

   OR **Start only database + S3 for local development** (option B — with hot-reload)
   ```bash
   docker-compose -f docker-compose.dev.yml up -d
   # In another terminal:
   source .venv/bin/activate
   alembic upgrade head
   uvicorn app.main:app --reload
   ```
   This gives you hot-reload when editing code.

3. **Verify app is running**
   ```bash
   curl http://localhost:8000/health
   ```

## Architecture

### Database Layer
- **PostgreSQL 16** with async SQLAlchemy 2.0
- **Alembic** for schema migrations
- **Lookup tables** (Ministry, Sector, Platform, Category, DocumentType)

### Storage Layer (S3)
- **LocalStack** for local development (see `docker-compose.yml`)
- **AWS S3** for staging/production
- Pre-signed URLs for browser-direct upload
- Magic-byte validation (PDF, DOCX, JPEG, PNG, TIFF)
- Soft-delete only — blobs preserved for provenance

See **[docs/S3_UPLOADS.md](docs/S3_UPLOADS.md)** for complete file upload subsystem documentation.
