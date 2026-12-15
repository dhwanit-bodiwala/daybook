USE DaybookDB;


GO
CREATE OR ALTER PROCEDURE mart.usp_load_gold_from_silver
    @batch_id INT
AS
BEGIN
    SET NOCOUNT ON;
    SET XACT_ABORT ON;
    BEGIN TRY
        DROP TABLE IF EXISTS #dim_customer_stage, #dim_product_stage;
        WITH   cte_test1
        AS     (SELECT   customer_id,
                         country AS primary_country,
                         ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY COUNT(*) DESC,
                                                                              MAX(invoice_date) DESC) AS row_no,
                         MIN (
                             MIN (CASE WHEN is_cancellation = 0 THEN CAST (invoice_date AS DATE) END)
                         ) OVER (PARTITION BY customer_id) AS first_order_date,
                         MAX (
                             MAX (CASE WHEN is_cancellation = 0 THEN CAST (invoice_date AS DATE) END)
                         ) OVER (PARTITION BY customer_id) AS last_order_date
                FROM     clean.invoices
                GROUP BY customer_id,
                         country)
        SELECT customer_id,
               primary_country,
               first_order_date,
               last_order_date
        INTO   #dim_customer_stage
        FROM   cte_test1
        WHERE  row_no = 1;
        WITH   cte_test2
        AS     (SELECT stock_code,
                       COALESCE (description, 'unknown') AS description,
                       ROW_NUMBER() OVER (PARTITION BY stock_code ORDER BY CASE WHEN description IS NOT NULL THEN 0 ELSE 1 END,
                                                                           invoice_date DESC,
                                                                           raw_id DESC) AS row_no,
                       (CASE WHEN stock_code IN (
                           'POST',
                           'M',
                           'C2',
                           'D',
                           'ADJUST',
                           'ADJUST2',
                           'BANK CHARGES',
                           'DOT',
                           'CRUK',
                           'TEST001',
                           'TEST002'
                       ) THEN 1 ELSE 0 END) AS is_non_product_fee
                FROM   clean.invoices)
        SELECT stock_code,
               description,
               is_non_product_fee
        INTO   #dim_product_stage
        FROM   cte_test2
        WHERE  row_no = 1;
        BEGIN TRANSACTION;
        MERGE INTO mart.dim_customer
         AS target
        USING #dim_customer_stage AS source ON target.customer_id = source.customer_id
        WHEN MATCHED THEN UPDATE 
        SET target.primary_country  = source.primary_country,
            target.first_order_date = source.first_order_date,
            target.last_order_date  = source.last_order_date,
            target.updated_at       = sysutcdatetime()
        WHEN NOT MATCHED BY TARGET THEN INSERT (
            customer_id,
            primary_country,
            first_order_date,
            last_order_date
        ) VALUES (source.customer_id, source.primary_country, source.first_order_date, source.last_order_date);
        MERGE INTO mart.dim_product
         AS target
        USING #dim_product_stage AS source ON target.stock_code = source.stock_code
        WHEN MATCHED THEN UPDATE 
        SET target.description        = source.description,
            target.is_non_product_fee = source.is_non_product_fee,
            target.updated_at         = sysutcdatetime()
        WHEN NOT MATCHED BY TARGET THEN INSERT (
            stock_code,
            description,
            is_non_product_fee
        ) VALUES (source.stock_code, source.description, source.is_non_product_fee);
        DELETE mart.fact_sales
        WHERE  batch_id = @batch_id;
        INSERT INTO mart.fact_sales (
            raw_id,
            batch_id,
            invoice_no,
            date_key,
            invoice_ts,
            customer_id,
            stock_code,
            quantity,
            unit_price
        )
        SELECT raw_id,
               batch_id,
               invoice_no,
               CAST (CONVERT (CHAR (8), invoice_date, 112) AS INT) AS datekey,
               invoice_date,
               customer_id,
               stock_code,
               quantity,
               unit_price
        FROM   clean.invoices
        WHERE  batch_id = @batch_id
               AND is_cancellation = 0;
        DELETE mart.fact_cancellations
        WHERE  batch_id = @batch_id;
        INSERT INTO mart.fact_cancellations (
            raw_id,
            batch_id,
            invoice_no,
            date_key,
            invoice_ts,
            customer_id,
            stock_code,
            quantity,
            unit_price
        )
        SELECT raw_id,
               batch_id,
               invoice_no,
               CAST (CONVERT (CHAR (8), invoice_date, 112) AS INT) AS datekey,
               invoice_date,
               customer_id,
               stock_code,
               quantity,
               unit_price
        FROM   clean.invoices
        WHERE  batch_id = @batch_id
               AND is_cancellation = 1;
        UPDATE meta.pipeline_runs
        SET    status       = 'completed',
               completed_at = sysutcdatetime()
        WHERE  batch_id = @batch_id;
        COMMIT TRANSACTION;
    END TRY
    BEGIN CATCH
        IF @@TRANCOUNT > 0
            ROLLBACK;
        UPDATE meta.pipeline_runs
        SET    status       = 'failed',
               completed_at = sysutcdatetime()
        WHERE  batch_id = @batch_id;
        THROW;
    END CATCH
END


GO