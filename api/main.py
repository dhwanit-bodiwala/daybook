from fastapi import FastAPI, HTTPException, Query, Path
from api.schemas import HealthResponse, PipelineRun, MonthlyCohort, MonthlyKPI, CustomerRFM, QuarantineSummary, TopProduct, CustomerProfile
from api.queries import check_db_health, get_pipeline_runs, get_monthly_kpis, get_customer_rfm, get_monthly_cohorts, get_quarantine_summary, get_top_products, get_customer_by_id
from datetime import date


app = FastAPI(title="Daybook Analytics API", version="0.1.0")

@app.get("/health",response_model=HealthResponse,tags=["System"])
def check_health():

    flag = check_db_health()

    if flag:
        return {"status": "ok", "database": "connected"}
    else:
        raise HTTPException(status_code=503,detail='Database Unavailable')

@app.get("/pipeline/runs",response_model=list[PipelineRun],tags=["Pipeline"])
def pipeline_runs(limit : int = Query(default=20, ge=1, le=100)):

    rows = get_pipeline_runs(limit=limit)

    return rows

@app.get("/analytics/monthly-kpis",response_model=list[MonthlyKPI],tags=["Analytics"])
def monthly_kpis(year : int | None = Query(default=None, ge=2009, le=2030)):

    rows = get_monthly_kpis(year=year)

    return rows

@app.get("/analytics/rfm",response_model=list[CustomerRFM],tags=["Analytics"])
def rfm(segment : str | None = None, country : str | None = None, limit : int = Query(default=50, ge=1, le=500)):

    rows = get_customer_rfm(segment=segment,country=country,limit=limit)

    return rows

@app.get("/analytics/cohorts",response_model=list[MonthlyCohort],tags=["Analytics"])
def get_cohort(cohort_month : date | None = None, max_month_index : int | None = Query(default=None, ge=0, le=36)):

    rows = get_monthly_cohorts(cohort_month=cohort_month, max_month_index=max_month_index)

    return rows


@app.get("/pipeline/quarantine",response_model=list[QuarantineSummary],tags=["Pipeline"])
def quarantine(batch_id : int | None = Query(default=None, ge=1)):

    rows = get_quarantine_summary(batch_id=batch_id)

    return rows

@app.get("/analytics/top-products",response_model=list[TopProduct],tags=["Analytics"])
def top_product(limit : int = Query(default=20, ge=1, le=200), exclude_fees: bool = True):

    rows = get_top_products(limit=limit,exclude_fees=exclude_fees)

    return rows

@app.get("/analytics/customers/{customer_id}",response_model=CustomerProfile,tags=["Analytics"])
def customers(customer_id : int = Path(ge=1, le=2_147_483_647)):

    rows = get_customer_by_id(customer_id=customer_id)

    if rows is None:
        raise HTTPException(status_code=404,detail=f'Customer {customer_id} not found')

    return rows