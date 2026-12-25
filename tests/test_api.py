from fastapi.testclient import TestClient
from api.main import app

client = TestClient(app)

def test_health_ok():

    res = client.get('/health')
    assert res.status_code == 200
    assert res.json() == {'status' : 'ok', 'database' : 'connected'}

def test_pipeline_runs_reconcile():

    res = client.get('/pipeline/runs?limit=5')
    assert res.status_code == 200
    data = res.json()
    assert len(data) >= 2
    for i in data:
        assert i['status'] == 'completed'
        assert i["raw_row_count"] == i["sales_row_count"] + i["cancellation_row_count"] + i["quarantine_row_count"]

def test_quarantine_summary_adds_to_100():

    res = client.get('/pipeline/quarantine')

    assert res.status_code == 200

    data = res.json()
    assert len(data) > 0

    assert 99.5 <= sum(float(i["share_pct"]) for i in data) <= 100.5

def test_monthly_kpis_year_filter():

    res = client.get('/analytics/monthly-kpis?year=2010')

    assert res.status_code == 200

    data = res.json()
    assert len(data) == 12
    
    assert all(i["year"] == 2010 for i in data)

def test_rfm_and_cohorts_filters():

    res = client.get('/analytics/rfm?segment=Champions&limit=5')

    assert res.status_code == 200

    data = res.json()
    assert 1 <= len(data) <= 5

    assert all(i["rfm_segment"] == "Champions" for i in data)

    res2 = client.get('/analytics/cohorts?max_month_index=3')

    assert res2.status_code == 200

    data2 = res2.json()
    assert len(data2) > 0

    assert all(row["month_index"] <= 3 for row in data2)

def test_top_products_excludes_fees():

    res = client.get('/analytics/top-products?limit=10&exclude_fees=true')

    assert res.status_code == 200

    data = res.json()
    assert len(data) == 10

    assert all(i["is_non_product_fee"] is False for i in data)

def test_customer_lookup_and_error_codes():

    res = client.get('/analytics/customers/14646')

    assert res.status_code == 200
    assert res.json()['customer_id'] == 14646

    res2 = client.get('/analytics/customers/99999999')

    assert res2.status_code == 404

    res3 = client.get('/pipeline/runs?limit=0')

    assert res3.status_code == 422