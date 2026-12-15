USE DaybookDB;


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_sales_batch_id'
                      AND object_id = OBJECT_ID('mart.fact_sales'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_sales_batch_id
            ON mart.fact_sales(batch_id);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_sales_date_key'
                      AND object_id = OBJECT_ID('mart.fact_sales'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_sales_date_key
            ON mart.fact_sales(date_key)
            INCLUDE(customer_id, stock_code, invoice_no, line_total);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_sales_customer_id'
                      AND object_id = OBJECT_ID('mart.fact_sales'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_sales_customer_id
            ON mart.fact_sales(customer_id)
            INCLUDE(date_key, invoice_no, line_total);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_sales_stock_code'
                      AND object_id = OBJECT_ID('mart.fact_sales'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_sales_stock_code
            ON mart.fact_sales(stock_code)
            INCLUDE(quantity, line_total);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_cancellations_batch_id'
                      AND object_id = OBJECT_ID('mart.fact_cancellations'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_cancellations_batch_id
            ON mart.fact_cancellations(batch_id);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_cancellations_date_key'
                      AND object_id = OBJECT_ID('mart.fact_cancellations'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_cancellations_date_key
            ON mart.fact_cancellations(date_key)
            INCLUDE(customer_id, line_total);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_fact_cancellations_customer_id'
                      AND object_id = OBJECT_ID('mart.fact_cancellations'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_fact_cancellations_customer_id
            ON mart.fact_cancellations(customer_id)
            INCLUDE(line_total);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_clean_invoices_batch_id'
                      AND object_id = OBJECT_ID('clean.invoices'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_clean_invoices_batch_id
            ON clean.invoices(batch_id)
            INCLUDE(is_cancellation);
    END


GO
IF NOT EXISTS (SELECT 1
               FROM   sys.indexes
               WHERE  name = 'ix_quarantine_batch_id'
                      AND object_id = OBJECT_ID('quarantine.rejected_invoices'))
    BEGIN
        CREATE NONCLUSTERED INDEX ix_quarantine_batch_id
            ON quarantine.rejected_invoices(batch_id)
            INCLUDE(failure_reason);
    END


GO
SELECT CASE WHEN (SELECT COUNT(*)
                  FROM   raw.invoices) - ((SELECT COUNT(*)
                                           FROM   mart.fact_sales) + (SELECT COUNT(*)
                                                                      FROM   mart.fact_cancellations) + (SELECT COUNT(*)
                                                                                                         FROM   quarantine.rejected_invoices)) = 0 THEN 'yes' ELSE 'no' END AS [Row conservation]
UNION ALL
SELECT CASE WHEN (SELECT count(*)
                  FROM   clean.invoices) - ((SELECT count(*)
                                             FROM   mart.fact_sales) + (SELECT count(*)
                                                                        FROM   mart.fact_cancellations)) = 0 THEN 'yes' ELSE 'no' END AS [Silver-to-Gold row parity]
UNION ALL
SELECT CASE WHEN (SELECT sum(quantity * unit_price)
                  FROM   clean.invoices
                  WHERE  is_cancellation = 0) = (SELECT sum(line_total)
                                                 FROM   mart.fact_sales)
                 AND (SELECT sum(quantity * unit_price)
                      FROM   clean.invoices
                      WHERE  is_cancellation = 0) = (SELECT sum(gross_sales)
                                                     FROM   mart.vw_monthly_kpis) THEN 'yes' ELSE 'no' END AS [Revenue parity];