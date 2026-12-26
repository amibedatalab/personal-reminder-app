from alembic import context
from sqlalchemy import create_engine, pool, text
from app.config import database_url
from app.database import Base

# Keep the version table and application tables out of Supabase's public API schema.
engine = create_engine(database_url(), poolclass=pool.NullPool, hide_parameters=True)
with engine.begin() as conn:
    conn.execute(text("CREATE SCHEMA IF NOT EXISTS roomi_private"))
    conn.execute(text("REVOKE ALL ON SCHEMA roomi_private FROM PUBLIC"))
    context.configure(connection=conn, target_metadata=Base.metadata,
                      include_schemas=True, version_table_schema="roomi_private",
                      include_name=lambda name, kind, parents: kind != "schema" or name == "roomi_private")
    with context.begin_transaction():
        context.run_migrations()
