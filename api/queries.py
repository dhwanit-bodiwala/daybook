from pipeline.db import get_connection
from datetime import date

#
def fetch_all_dicts(cur) -> list[dict]:
    
    columns = [col[0] for col in cur.description]
    return [dict(zip(columns, row)) for row in cur.fetchall()]

#
def fetch_one_dict(cur) -> dict | None:

    row = cur.fetchone()
    if row is None:
        return None
    columns = [col[0] for col in cur.description]
    return dict(zip(columns, row))


#
def check_db_health() -> bool:

    try:

        with get_connection() as conn:

            cur = conn.cursor()

            cur.execute("SELECT 1;")

            flag = cur.fetchone()

            if flag:
                return True
            else:
                return False

    except Exception:
        return False


#
def get_pipeline_runs(limit : int = 20) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        cur.execute("SELECT TOP (?) batch_id, source_file, file_hash, status, raw_row_count, sales_row_count, cancellation_row_count, quarantine_row_count, started_at, completed_at FROM meta.pipeline_runs ORDER BY batch_id DESC;",(limit,))

        rows = fetch_all_dicts(cur=cur)

        return rows


#
def get_monthly_kpis(year : int | None = None) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        sql = 'SELECT year, month, month_start, gross_sales, cancellation_amount, net_revenue, order_count, active_customers, cancellation_rate_pct FROM mart.vw_monthly_kpis'

        if year:
            sql += ' WHERE year = ? ORDER BY month_start ASC'

            cur.execute(sql,(year,))
            rows = fetch_all_dicts(cur=cur)
        
        else:
            sql += ' ORDER BY month_start ASC'
            cur.execute(sql)
            rows = fetch_all_dicts(cur=cur)

        return rows


#
def get_customer_rfm(segment : str | None = None, country : str | None = None, limit : int = 50) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        conditions = []
        params = [limit]

        if segment is not None:
            conditions.append('rfm_segment = ?')
            params.append(segment)

        if country is not None:
            conditions.append('primary_country = ?')
            params.append(country)

        sql = 'SELECT TOP (?) customer_id, primary_country, last_order_date, frequency, monetary, recency_days, r_score, f_score, m_score, rfm_segment FROM mart.vw_customer_rfm'

        if conditions:
            sql += ' WHERE ' + ' AND '.join(conditions)

        sql += ' ORDER BY monetary DESC'

        cur.execute(sql,tuple(params))

        rows = fetch_all_dicts(cur=cur)

        return rows



# 
def get_monthly_cohorts(cohort_month : date | None = None, max_month_index : int | None = None) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        conditions = []
        params : list = []

        if cohort_month is not None:
            conditions.append('cohort_month = ?')
            params.append(cohort_month)

        if max_month_index is not None:
            conditions.append('month_index <= ?')
            params.append(max_month_index)

        sql = 'SELECT cohort_month, month_index, active_customers, cohort_size, retention_pct FROM mart.vw_monthly_cohorts'

        if conditions:
            sql += ' WHERE ' + ' AND '.join(conditions)

        sql += ' ORDER BY cohort_month ASC, month_index ASC'

        cur.execute(sql,tuple(params))

        rows = fetch_all_dicts(cur=cur)

        return rows


#
def get_quarantine_summary(batch_id : int | None = None) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        sql = 'SELECT failure_reason, COUNT(*) AS rejected_count, CAST(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER () AS DECIMAL(5, 2)) AS share_pct FROM quarantine.rejected_invoices'

        if batch_id is not None:

            sql += ' WHERE batch_id = ?'
            sql += ' GROUP BY failure_reason'
            sql += ' ORDER BY rejected_count DESC'

            cur.execute(sql,(batch_id,))

        else:
            sql += ' GROUP BY failure_reason'
            sql += ' ORDER BY rejected_count DESC'

            cur.execute(sql)

        rows = fetch_all_dicts(cur=cur)

        return rows
    


#
def get_top_products(limit : int = 20, exclude_fees : bool = True) -> list[dict]:

    with get_connection() as conn:

        cur = conn.cursor()

        sql = 'SELECT TOP (?) p.stock_code, p.description, p.is_non_product_fee, SUM(f.quantity) AS total_quantity, SUM(f.line_total) AS total_revenue, COUNT(DISTINCT f.invoice_no) AS order_count FROM mart.fact_sales AS f INNER JOIN mart.dim_product AS p ON f.stock_code = p.stock_code'

        if exclude_fees:

            sql += ' WHERE p.is_non_product_fee = 0'
            sql += ' GROUP BY p.stock_code, p.description, p.is_non_product_fee'
            sql += ' ORDER BY total_revenue DESC'
            cur.execute(sql,(limit,))

        else:

            sql += ' GROUP BY p.stock_code, p.description, p.is_non_product_fee'
            sql += ' ORDER BY total_revenue DESC'
            cur.execute(sql,(limit,))

        rows = fetch_all_dicts(cur=cur)

        return rows


#
def get_customer_by_id(customer_id : int) -> dict | None:

    with get_connection() as conn:

        cur = conn.cursor()

        sql = 'SELECT c.customer_id, c.primary_country, c.first_order_date, c.last_order_date, r.frequency, r.monetary, r.recency_days, r.r_score, r.f_score, r.m_score, r.rfm_segment FROM mart.dim_customer AS c LEFT OUTER JOIN mart.vw_customer_rfm AS r ON c.customer_id = r.customer_id WHERE c.customer_id = ?;'

        cur.execute(sql,(customer_id,))

        row = fetch_one_dict(cur=cur)

        return row