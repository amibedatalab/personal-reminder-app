"""Private Roomi accounts and rotating refresh sessions."""
from alembic import op
import sqlalchemy as sa

revision = "0001_accounts"
down_revision = None
schema = "roomi_private"


def upgrade():
    op.create_table("accounts",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("full_name", sa.String(120), nullable=False),
        sa.Column("email", sa.String(254), nullable=False, unique=True),
        sa.Column("password_hash", sa.String(255), nullable=False),
        schema=schema)
    op.create_table("sessions",
        sa.Column("id", sa.String(36), primary_key=True),
        sa.Column("account_id", sa.String(36), sa.ForeignKey("roomi_private.accounts.id", ondelete="CASCADE"), nullable=False),
        sa.Column("refresh_digest", sa.String(64), nullable=False, unique=True),
        sa.Column("expires", sa.BigInteger, nullable=False),
        schema=schema)
    op.create_index("ix_roomi_private_sessions_account_id", "sessions", ["account_id"], schema=schema)


def downgrade():
    op.drop_table("sessions", schema=schema)
    op.drop_table("accounts", schema=schema)
