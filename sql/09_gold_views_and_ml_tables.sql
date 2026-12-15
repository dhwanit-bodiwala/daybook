USE DaybookDB;


GO
CREATE OR ALTER VIEW mart.vw_monthly_kpis
AS
WITH   cte_sales
AS     (SELECT   YEAR(invoice_ts) AS [year],
                 MONTH(invoice_ts) AS [month],
                 DATEFROMPARTS (
                     YEAR (invoice_ts),
                     MONTH (invoice_ts),
                     1
                 ) AS [date],
                 SUM(line_total) AS gross_sales,
                 COUNT(DISTINCT invoice_no) AS order_count,
                 COUNT(DISTINCT customer_id) AS active_customers
        FROM     mart.fact_sales
        GROUP BY YEAR(invoice_ts),
                 MONTH(invoice_ts)),
       cte_cancellations
AS     (SELECT   YEAR(invoice_ts) AS [year],
                 MONTH(invoice_ts) AS [month],
                 SUM(line_total) AS cancellation_amount
        FROM     mart.fact_cancellations
        GROUP BY YEAR(invoice_ts),
                 MONTH(invoice_ts))
SELECT a.[year],
       a.[month],
       a.[date] AS month_start,
       a.gross_sales,
       ISNULL(b.cancellation_amount, 0) AS cancellation_amount,
       (a.gross_sales + ISNULL(b.cancellation_amount, 0)) AS net_revenue,
       a.order_count,
       a.active_customers,
       CAST (ROUND (
                 (ABS (
                      ISNULL (
                          b.cancellation_amount,
                          0
                      )
                  ) * 100 / NULLIF (a.gross_sales, 0)),
                 2
             ) AS DECIMAL (6, 2)) AS cancellation_rate_pct
FROM   cte_sales AS a
       LEFT OUTER JOIN
       cte_cancellations AS b
       ON a.[year] = b.[year]
          AND a.[month] = b.[month];


GO
----------------------------------------------------------------------------
CREATE OR ALTER VIEW mart.vw_customer_rfm
AS
WITH   customer_metrics
AS     (SELECT   a.customer_id,
                 d.primary_country,
                 max(c.full_date) AS last_order_date,
                 count(DISTINCT invoice_no) AS frequency,
                 sum(line_total) AS monetary
        FROM     mart.fact_sales AS a
                 INNER JOIN
                 mart.dim_product AS b
                 ON a.stock_code = b.stock_code
                 INNER JOIN
                 mart.dim_date AS c
                 ON a.date_key = c.date_key
                 INNER JOIN
                 mart.dim_customer AS d
                 ON a.customer_id = d.customer_id
        WHERE    b.is_non_product_fee = 0
        GROUP BY a.customer_id,
                 d.primary_country),
       customer_recency
AS     (SELECT *,
               datediff (
                   day,
                   last_order_date,
                   max (last_order_date) OVER ()
               ) AS recency_days
        FROM   customer_metrics),
       rfm_scores
AS     (SELECT *,
               ntile(5) OVER (ORDER BY recency_days DESC) r_score,
               ntile(5) OVER (ORDER BY frequency ASC) f_score,
               ntile(5) OVER (ORDER BY monetary ASC) m_score
        FROM   customer_recency)
SELECT *,
       (CASE WHEN r_score >= 4
                  AND f_score >= 4
                  AND m_score >= 4 THEN 'Champions' WHEN r_score >= 3
                                                         AND f_score >= 3 THEN 'Loyal' WHEN r_score >= 4 THEN 'Potential Loyalists' WHEN r_score <= 2
                                                                                                                                         AND f_score >= 3 THEN 'At Risk' WHEN r_score <= 2
                                                                                                                                                                              AND f_score <= 2 THEN 'Hibernating' ELSE 'Needs Attention' END) AS rfm_segment
FROM   rfm_scores;


GO
---------------------------------------------------------------------------------------------
CREATE OR ALTER VIEW mart.vw_monthly_cohorts
AS
WITH   customer_months
AS     (SELECT DISTINCT a.customer_id,
                        DATEFROMPARTS(c.year, c.month, 1) AS order_month
        FROM   mart.fact_sales AS a
               INNER JOIN
               mart.dim_product AS b
               ON a.stock_code = b.stock_code
               INNER JOIN
               mart.dim_date AS c
               ON c.date_key = a.date_key
        WHERE  b.is_non_product_fee = 0),
       customer_cohorts
AS     (SELECT *,
               min(order_month) OVER (PARTITION BY customer_id) AS cohort_month
        FROM   customer_months),
       cohort_activity
AS     (SELECT   cohort_month,
                 DATEDIFF(MONTH, cohort_month, order_month) AS month_index,
                 count(DISTINCT customer_id) AS active_customers
        FROM     customer_cohorts
        GROUP BY cohort_month,
                 DATEDIFF(MONTH, cohort_month, order_month)),
       cohort_sized
AS     (SELECT cohort_month,
               month_index,
               active_customers,
               MAX(CASE WHEN month_index = 0 THEN active_customers END) OVER (PARTITION BY cohort_month) AS cohort_size
        FROM   cohort_activity)
SELECT cohort_month,
       month_index,
       active_customers,
       cohort_size,
       CAST (active_customers * 100.0 / NULLIF (cohort_size, 0) AS DECIMAL (5, 2)) AS retention_pct
FROM   cohort_sized;


GO
-------------------------------------------------------------------------------------------------------------------
IF object_id('mart.churn_predictions', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.churn_predictions (
            prediction_id     INT            IDENTITY (1, 1) PRIMARY KEY,
            customer_id       INT            NOT NULL,
            model_version     VARCHAR (50)   NOT NULL,
            churn_probability DECIMAL (5, 4) NOT NULL CHECK (churn_probability BETWEEN 0 AND 1),
            risk_tier         VARCHAR (20)   NOT NULL CHECK (risk_tier IN (
                                                          'Low',
                                                          'Medium',
                                                          'High'
                                                      )),
            top_driver        VARCHAR (100)  NULL,
            scored_at         DATETIME2      DEFAULT sysutcdatetime() NOT NULL,
            UNIQUE (customer_id, model_version),
            FOREIGN KEY (customer_id) REFERENCES mart.dim_customer (customer_id)
        );
    END


GO