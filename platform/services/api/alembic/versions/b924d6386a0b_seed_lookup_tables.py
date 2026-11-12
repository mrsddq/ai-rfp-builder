"""seed_lookup_tables

Revision ID: b924d6386a0b
Revises: eb13dae4ecaf
Create Date: 2026-08-21 00:50:04.342198

"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'b924d6386a0b'
down_revision: Union[str, Sequence[str], None] = 'eb13dae4ecaf'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    """Seed lookup tables with initial data."""
    op.execute("""
        INSERT INTO ministries (code, name, is_active, sort_order) VALUES
        ('MOD', 'Ministry of Defence', true, 10),
        ('MOP', 'Ministry of Power', true, 20),
        ('MOH', 'Ministry of Health', true, 30),
        ('MOEF', 'Ministry of Environment, Forest and Climate Change', true, 40);
    """)

    op.execute("""
        INSERT INTO sectors (code, name, is_active, sort_order) VALUES
        ('ENERGY', 'Energy', true, 10),
        ('HEALTH', 'Health', true, 20),
        ('TRANSPORT', 'Transport', true, 30),
        ('DEFENCE', 'Defence', true, 40),
        ('TELECOM', 'Telecom', true, 50);
    """)

    op.execute("""
        INSERT INTO procurement_platforms (code, name, is_active, sort_order) VALUES
        ('GeM', 'Government e-Marketplace', true, 10),
        ('NPROCURE', 'National Portal for Procurement', true, 20),
        ('TENDER', 'Ministry Tender Portal', true, 30);
    """)

    op.execute("""
        INSERT INTO categories (code, name, is_active, sort_order) VALUES
        ('GOODS', 'Goods', true, 10),
        ('SERVICES', 'Services', true, 20),
        ('WORKS', 'Works', true, 30);
    """)

    op.execute("""
        INSERT INTO document_types (code, name, is_active, sort_order) VALUES
        ('RFP', 'Request for Proposal', true, 10),
        ('RFQ', 'Request for Quotation', true, 20),
        ('EOI', 'Expression of Interest', true, 30),
        ('TENDER', 'Tender Notice', true, 40);
    """)


def downgrade() -> None:
    """Downgrade schema."""
    op.execute("DELETE FROM document_types;")
    op.execute("DELETE FROM categories;")
    op.execute("DELETE FROM procurement_platforms;")
    op.execute("DELETE FROM sectors;")
    op.execute("DELETE FROM ministries;")
