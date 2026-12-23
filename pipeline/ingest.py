import hashlib
import sys
import time
from pathlib import Path

import pyodbc

from pipeline.db import get_connection

CHUNK_SIZE = 65_536

CONTAINER_MOUNT_MAP = {
    "batches": "/var/opt/mssql/batches",
    "raw": "/var/opt/mssql/import",
}


def compute_file_hash(file_path: Path) -> str:
    """Compute the SHA-256 hex digest of a file in fixed-size binary chunks."""
    hasher = hashlib.sha256()
    with open(file_path, mode="rb") as f:
        while chunk := f.read(CHUNK_SIZE):
            hasher.update(chunk)
    return hasher.hexdigest()


def find_existing_batch(
    conn: pyodbc.Connection, file_hash: str
) -> tuple[int, str] | None:
    """Return (batch_id, status) if this file hash is already running or completed."""
    cur = conn.cursor()
    cur.execute(
        """
        SELECT TOP 1 batch_id, status
        FROM meta.pipeline_runs
        WHERE file_hash = ?
          AND status IN ('running', 'completed')
        ORDER BY batch_id DESC;
        """,
        (file_hash,),
    )
    row = cur.fetchone()
    if row is None:
        return None
    return int(row[0]), str(row[1])


def resolve_container_path(file_path: Path) -> str:
    """Map a host CSV path to its read-only bind-mount path inside the SQL container."""
    resolved = file_path.resolve()

    if "'" in resolved.name:
        raise ValueError(f"Unsafe filename (contains single quote): {resolved.name}")

    container_dir = CONTAINER_MOUNT_MAP.get(resolved.parent.name)
    if container_dir is None:
        allowed = ", ".join(CONTAINER_MOUNT_MAP.keys())
        raise ValueError(
            f"Unsupported folder '{resolved.parent.name}'. "
            f"Place CSV files inside one of: {allowed}"
        )

    return f"{container_dir}/{resolved.name}"


def register_batch(conn: pyodbc.Connection, filename: str, file_hash: str) -> int:
    """Insert a new 'running' audit record in meta.pipeline_runs and return batch_id."""
    cur = conn.cursor()
    cur.execute(
        """
        INSERT INTO meta.pipeline_runs (source_file, file_hash, status)
        OUTPUT INSERTED.batch_id
        VALUES (?, ?, 'running');
        """,
        (filename, file_hash),
    )
    batch_id = int(cur.fetchone()[0])
    conn.commit()
    return batch_id


def load_bronze(conn: pyodbc.Connection, batch_id: int, container_path: str) -> int:
    """Bulk-load a CSV into raw.invoices via #raw_stage and record raw_row_count."""
    cur = conn.cursor()
    try:
        cur.execute("DROP TABLE IF EXISTS #raw_stage;")
        cur.execute(
            """
            CREATE TABLE #raw_stage (
                invoice_no   NVARCHAR(50)  NULL,
                stock_code   NVARCHAR(50)  NULL,
                description  NVARCHAR(255) NULL,
                quantity     NVARCHAR(50)  NULL,
                invoice_date NVARCHAR(50)  NULL,
                unit_price   NVARCHAR(50)  NULL,
                customer_id  NVARCHAR(50)  NULL,
                country      NVARCHAR(100) NULL
            );
            """
        )
        cur.execute(
            f"""
            BULK INSERT #raw_stage
            FROM '{container_path}'
            WITH (
                FORMAT = 'csv',
                FIRSTROW = 2,
                FIELDTERMINATOR = ',',
                ROWTERMINATOR = '0x0a',
                TABLOCK
            );
            """
        )
        cur.execute(
            """
            INSERT INTO raw.invoices (
                invoice_no, stock_code, description, quantity,
                invoice_date, unit_price, customer_id, country, batch_id
            )
            SELECT
                invoice_no, stock_code, description, quantity,
                invoice_date, unit_price, customer_id, country, ?
            FROM #raw_stage;
            """,
            (batch_id,),
        )
        loaded_rows = cur.rowcount

        cur.execute(
            """
            UPDATE meta.pipeline_runs
            SET raw_row_count = ?
            WHERE batch_id = ?;
            """,
            (loaded_rows, batch_id),
        )
        cur.execute("DROP TABLE IF EXISTS #raw_stage;")
        conn.commit()
        return loaded_rows

    except Exception:
        conn.rollback()
        cur.execute(
            """
            UPDATE meta.pipeline_runs
            SET status = 'failed',
                completed_at = SYSUTCDATETIME()
            WHERE batch_id = ?;
            """,
            (batch_id,),
        )
        conn.commit()
        raise


def run_elt_procedures(batch_id: int) -> None:
    """Execute Silver and Gold stored procedures with T-SQL-managed transactions."""
    with get_connection(autocommit=True) as conn:
        cur = conn.cursor()
        cur.execute("EXEC clean.usp_load_silver_from_bronze @batch_id = ?;", (batch_id,))
        cur.execute("EXEC mart.usp_load_gold_from_silver @batch_id = ?;", (batch_id,))


def verify_batch(conn: pyodbc.Connection, batch_id: int) -> tuple[int, str, int, int, int, int]:
    """Verify completed status and strict Bronze = Sales + Cancellations + Quarantine parity."""
    cur = conn.cursor()
    cur.execute(
        """
        SELECT
            batch_id,
            status,
            raw_row_count,
            sales_row_count,
            cancellation_row_count,
            quarantine_row_count
        FROM meta.pipeline_runs
        WHERE batch_id = ?;
        """,
        (batch_id,),
    )
    row = cur.fetchone()
    if row is None:
        raise RuntimeError(f"Audit record missing for batch_id={batch_id}")

    run_id, status, raw_cnt, sales_cnt, cancel_cnt, quar_cnt = row

    if status != "completed":
        raise RuntimeError(f"Batch {run_id} ended with unexpected status: '{status}'")

    counts = (raw_cnt, sales_cnt, cancel_cnt, quar_cnt)
    if any(c is None for c in counts):
        raise RuntimeError(f"Batch {run_id} has incomplete row counts: {counts}")

    accounted = sales_cnt + cancel_cnt + quar_cnt
    if raw_cnt != accounted:
        raise RuntimeError(
            f"Reconciliation mismatch for batch {run_id}: "
            f"raw={raw_cnt:,}, accounted={accounted:,} "
            f"(sales={sales_cnt:,}, cancel={cancel_cnt:,}, quarantine={quar_cnt:,})"
        )

    return run_id, status, raw_cnt, sales_cnt, cancel_cnt, quar_cnt


def ingest_file(file_path: Path) -> int | None:
    """Orchestrate idempotent Bronze -> Silver -> Gold ingestion for a single CSV file."""
    if not file_path.exists():
        raise FileNotFoundError(f"File not found: {file_path}")

    started = time.perf_counter()
    filename = file_path.name
    file_hash = compute_file_hash(file_path)
    container_path = resolve_container_path(file_path)

    with get_connection() as conn:
        existing = find_existing_batch(conn, file_hash)
        if existing is not None:
            existing_id, existing_status = existing
            print(
                f"Skipping '{filename}': already {existing_status} as batch_id={existing_id}."
            )
            return None

        batch_id = register_batch(conn, filename=filename, file_hash=file_hash)
        load_bronze(conn, batch_id=batch_id, container_path=container_path)

    run_elt_procedures(batch_id=batch_id)

    with get_connection() as conn:
        run_id, status, raw_cnt, sales_cnt, cancel_cnt, quar_cnt = verify_batch(
            conn, batch_id
        )

    elapsed = time.perf_counter() - started
    print(
        f"Batch {run_id} [{status}] in {elapsed:.2f}s | "
        f"raw={raw_cnt:,} | sales={sales_cnt:,} | "
        f"cancellations={cancel_cnt:,} | quarantine={quar_cnt:,}"
    )
    return run_id


if __name__ == "__main__":
    if len(sys.argv) != 2:
        print("Usage: python -m pipeline.ingest <csv_path>")
        sys.exit(1)

    ingest_file(Path(sys.argv[1]))