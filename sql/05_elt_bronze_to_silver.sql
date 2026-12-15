USE DaybookDB;


GO
CREATE OR ALTER PROCEDURE clean.usp_load_silver_from_bronze
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @sales AS INT;
    DECLARE @cancellation AS INT;
    DECLARE @quarantine AS INT;
    DROP TABLE IF EXISTS #classified;
    WITH   parsed
    AS     (SELECT raw_id,
                   batch_id,
                   UPPER (
                       NULLIF (TRIM (invoice_no), '')
                   ) AS clean_invoice_no,
                   UPPER (
                       NULLIF (TRIM (stock_code), '')
                   ) AS clean_stock_code,
                   NULLIF (TRIM(description), '') AS clean_description,
                   NULLIF (TRIM(country), '') AS clean_country,
                   NULLIF (TRIM(customer_id), '') AS clean_customer_str,
                   TRY_CAST (quantity AS INT) AS qty_int,
                   TRY_CAST (unit_price AS DECIMAL (12, 2)) AS price_dec,
                   TRY_CAST (invoice_date AS DATETIME2 (0)) AS inv_dt,
                   TRY_CAST (TRY_CAST (customer_id AS DECIMAL (12, 2)) AS INT) AS cust_int,
                   CASE WHEN UPPER (
                                 TRIM (invoice_no)
                             ) LIKE 'C%' THEN CAST (1 AS BIT) ELSE CAST (0 AS BIT) END AS is_cancellation,
                   ROW_NUMBER() OVER (PARTITION BY invoice_no,
                                                   stock_code,
                                                   description,
                                                   quantity,
                                                   invoice_date,
                                                   unit_price,
                                                   customer_id,
                                                   country ORDER BY raw_id) AS rn
            FROM   raw.invoices
            WHERE  batch_id = @batch_id),
           classified
    AS     (SELECT raw_id,
                   batch_id,
                   clean_invoice_no,
                   clean_stock_code,
                   clean_description,
                   qty_int,
                   inv_dt,
                   price_dec,
                   cust_int,
                   clean_country,
                   is_cancellation,
                   CASE WHEN rn > 1 THEN 'EXACT_DUPLICATE' WHEN clean_invoice_no IS NULL
                                                                OR clean_stock_code IS NULL
                                                                OR clean_country IS NULL
                                                                OR qty_int IS NULL
                                                                OR price_dec IS NULL
                                                                OR inv_dt IS NULL
                                                                OR (clean_customer_str IS NOT NULL
                                                                    AND cust_int IS NULL) THEN 'INVALID_DATA_TYPE' WHEN clean_customer_str IS NULL THEN 'MISSING_CUSTOMER_ID' WHEN price_dec <= 0 THEN 'NON_POSITIVE_PRICE' WHEN is_cancellation = 1
                                                                                                                                                                                                                                 AND qty_int >= 0 THEN 'INVALID_CANCEL_QUANTITY' WHEN is_cancellation = 0
                                                                                                                                                                                                                                                                                      AND qty_int <= 0 THEN 'INVALID_SALE_QUANTITY' END AS failure_reason,
                   NULLIF (CONCAT_WS('|', CASE WHEN rn > 1 THEN 'EXACT_DUPLICATE' END, CASE WHEN clean_invoice_no IS NULL
                                                                                                 OR clean_stock_code IS NULL
                                                                                                 OR clean_country IS NULL
                                                                                                 OR qty_int IS NULL
                                                                                                 OR price_dec IS NULL
                                                                                                 OR inv_dt IS NULL
                                                                                                 OR (clean_customer_str IS NOT NULL
                                                                                                     AND cust_int IS NULL) THEN 'INVALID_DATA_TYPE' END, CASE WHEN clean_customer_str IS NULL THEN 'MISSING_CUSTOMER_ID' END, CASE WHEN price_dec <= 0 THEN 'NON_POSITIVE_PRICE' END, CASE WHEN is_cancellation = 1
                                                                                                                                                                                                                                                                                                AND qty_int >= 0 THEN 'INVALID_CANCEL_QUANTITY' END, CASE WHEN is_cancellation = 0
                                                                                                                                                                                                                                                                                                                                                               AND qty_int <= 0 THEN 'INVALID_SALE_QUANTITY' END), '') AS all_failure_reasons
            FROM   parsed)
    SELECT *
    INTO   #classified
    FROM   classified;
    BEGIN TRY
        BEGIN TRANSACTION;
        DELETE clean.invoices
        WHERE  batch_id = @batch_id;
        DELETE quarantine.rejected_invoices
        WHERE  batch_id = @batch_id;
        INSERT INTO quarantine.rejected_invoices (
            raw_id,
            batch_id,
            failure_reason,
            all_failure_reasons
        )
        SELECT raw_id,
               batch_id,
               failure_reason,
               all_failure_reasons
        FROM   #classified
        WHERE  failure_reason IS NOT NULL;
        INSERT INTO clean.invoices (
            raw_id,
            batch_id,
            invoice_no,
            stock_code,
            description,
            quantity,
            invoice_date,
            unit_price,
            customer_id,
            country,
            is_cancellation
        )
        SELECT raw_id,
               batch_id,
               clean_invoice_no,
               clean_stock_code,
               clean_description,
               qty_int,
               inv_dt,
               price_dec,
               cust_int,
               clean_country,
               is_cancellation
        FROM   #classified
        WHERE  failure_reason IS NULL;
        SELECT @sales = ISNULL (
                            SUM (CASE WHEN failure_reason IS NULL
                                           AND is_cancellation = 0 THEN 1 ELSE 0 END),
                            0
                        ),
               @cancellation = ISNULL (
                                   SUM (CASE WHEN failure_reason IS NULL
                                                  AND is_cancellation = 1 THEN 1 ELSE 0 END),
                                   0
                               ),
               @quarantine = ISNULL (
                                 SUM (CASE WHEN failure_reason IS NOT NULL THEN 1 ELSE 0 END),
                                 0
                             )
        FROM   #classified;
        UPDATE meta.pipeline_runs
        SET    sales_row_count        = @sales,
               cancellation_row_count = @cancellation,
               quarantine_row_count   = @quarantine
        WHERE  batch_id = @batch_id;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK;
        UPDATE meta.pipeline_runs
        SET    status       = 'failed',
               completed_at = SYSUTCDATETIME()
        WHERE  batch_id = @batch_id;
        THROW;
    END CATCH
    DROP TABLE IF EXISTS #classified;
END


GO