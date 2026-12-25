from pydantic import BaseModel
from datetime import datetime, date
from decimal import Decimal

class HealthResponse(BaseModel):

    status : str
    database : str

class PipelineRun(BaseModel):

    batch_id : int
    source_file : str
    file_hash : str | None
    status : str 
    raw_row_count : int | None
    sales_row_count : int | None
    cancellation_row_count : int | None
    quarantine_row_count : int | None
    started_at : datetime
    completed_at : datetime | None

class MonthlyKPI(BaseModel):

    year : int
    month : int
    month_start : date
    gross_sales : Decimal
    cancellation_amount : Decimal
    net_revenue : Decimal
    order_count : int
    active_customers : int
    cancellation_rate_pct : Decimal | None

class CustomerRFM(BaseModel):

    customer_id : int
    primary_country : str
    last_order_date : date
    frequency : int
    monetary : Decimal
    recency_days : int
    r_score : int
    f_score : int
    m_score : int
    rfm_segment : str

class MonthlyCohort(BaseModel):

    cohort_month : date
    month_index : int
    active_customers : int
    cohort_size : int
    retention_pct : Decimal | None


class QuarantineSummary(BaseModel):

    failure_reason : str
    rejected_count : int
    share_pct : Decimal


class TopProduct(BaseModel):

    stock_code : str
    description : str
    is_non_product_fee : bool
    total_quantity : int
    total_revenue : Decimal
    order_count : int


class CustomerProfile(BaseModel):

    customer_id : int
    primary_country : str
    first_order_date : date | None
    last_order_date : date | None
    frequency : int | None
    monetary : Decimal | None
    recency_days : int | None
    r_score : int | None
    f_score : int | None
    m_score : int | None
    rfm_segment : str | None