USE DaybookDB;


GO
INSERT  INTO meta.pipeline_runs (
    source_file,
    status
)
VALUES                          ('online_retail_II.csv', 'running');

DECLARE @loaded_rows AS INT;

DECLARE @batch_id AS INT;

SET @batch_id = SCOPE_IDENTITY();

DROP TABLE IF EXISTS #raw_stage;

CREATE TABLE #raw_stage (
    invoice_no   NVARCHAR (50)  NULL,
    stock_code   NVARCHAR (50)  NULL,
    description  NVARCHAR (255) NULL,
    quantity     NVARCHAR (50)  NULL,
    invoice_date NVARCHAR (50)  NULL,
    unit_price   NVARCHAR (50)  NULL,
    customer_id  NVARCHAR (50)  NULL,
    country      NVARCHAR (100) NULL
);

BEGIN TRANSACTION;

BEGIN TRY
    BULK INSERT #raw_stage FROM '/var/opt/mssql/import/online_retail_II.csv'
        WITH (FORMAT = 'csv', FIRSTROW = 2, FIELDTERMINATOR = ',', ROWTERMINATOR = '0x0a', TABLOCK);
    INSERT INTO raw.invoices (
        invoice_no,
        stock_code,
        description,
        quantity,
        invoice_date,
        unit_price,
        customer_id,
        country,
        batch_id
    )
    SELECT invoice_no,
           stock_code,
           description,
           quantity,
           invoice_date,
           unit_price,
           customer_id,
           country,
           @batch_id
    FROM   #raw_stage;
    SET @loaded_rows = @@ROWCOUNT;
    UPDATE meta.pipeline_runs
    SET    raw_row_count = @loaded_rows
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

DROP TABLE IF EXISTS #raw_stage;

SELECT count(*) AS count
FROM   raw.invoices;


GO
SELECT *
FROM   meta.pipeline_runs;


GO
SELECT TOP 5 *
FROM   raw.invoices;


GO
SELECT *
FROM   raw.invoices
WHERE  invoice_no = '489434'
       AND stock_code = '22041';

SELECT count(*)
FROM   raw.invoices
WHERE  quantity IS NOT NULL
       AND TRY_CAST (quantity AS INT) IS NULL;

SELECT count(*)
FROM   raw.invoices
WHERE  unit_price IS NOT NULL
       AND TRY_CAST (unit_price AS DECIMAL (12, 2)) IS NULL;

SELECT count(*)
FROM   raw.invoices
WHERE  invoice_date IS NOT NULL
       AND TRY_CAST (invoice_date AS DATETIME2) IS NULL;

SELECT count(*)
FROM   raw.invoices
WHERE  customer_id IS NOT NULL
       AND TRY_CAST (customer_id AS INT) IS NULL;

SELECT count(*)
FROM   raw.invoices
WHERE  customer_id IS NOT NULL
       AND TRY_CAST (customer_id AS DECIMAL (12, 2)) IS NULL;

SELECT count(*)
FROM   raw.invoices
WHERE  invoice_no IS NULL
       OR rtrim (
              ltrim (invoice_no)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  stock_code IS NULL
       OR rtrim (
              ltrim (stock_code)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  description IS NULL
       OR rtrim (
              ltrim (description)
          ) = ''; -- 4382

SELECT count(*)
FROM   raw.invoices
WHERE  quantity IS NULL
       OR rtrim (
              ltrim (quantity)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  invoice_date IS NULL
       OR rtrim (
              ltrim (invoice_date)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  unit_price IS NULL
       OR rtrim (
              ltrim (unit_price)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  customer_id IS NULL
       OR rtrim (
              ltrim (customer_id)
          ) = ''; -- 243007

SELECT count(*)
FROM   raw.invoices
WHERE  country IS NULL
       OR rtrim (
              ltrim (country)
          ) = ''; -- 0

SELECT count(*)
FROM   raw.invoices
WHERE  upper(invoice_no) LIKE 'C%'; -- 19494

SELECT count(*)
FROM   raw.invoices
WHERE  upper(invoice_no) LIKE 'C%'
       AND (quantity >= 0); -- 1

SELECT count(*)
FROM   raw.invoices
WHERE  upper(invoice_no) NOT LIKE 'C%'
       AND quantity <= 0; -- 3457

SELECT count(*)
FROM   raw.invoices
WHERE  TRY_CAST (unit_price AS DECIMAL (12, 2)) <= 0; -- 6225

SELECT count(*)
FROM   raw.invoices
WHERE  TRY_CAST (unit_price AS DECIMAL (12, 2)) = 0;

SELECT count(*)
FROM   raw.invoices
WHERE  TRY_CAST (unit_price AS DECIMAL (12, 2)) < 0;

SELECT *
FROM   raw.invoices
WHERE  TRY_CAST (unit_price AS DECIMAL (12, 2)) < 0;

SELECT   stock_code,
         count(*) AS row_count,
         min(description)
FROM     raw.invoices
WHERE    stock_code NOT LIKE '%[0-9]%'
         OR len(stock_code) < 5
GROUP BY stock_code
ORDER BY row_count ASC;

SELECT count(*)
FROM   (SELECT   DISTINCT invoice_no,
                          stock_code,
                          description,
                          quantity,
                          invoice_date,
                          unit_price,
                          customer_id,
                          country
        FROM     raw.invoices
        GROUP BY invoice_no,
                 stock_code,
                 description,
                 quantity,
                 invoice_date,
                 unit_price,
                 customer_id,
                 country) AS t;

SELECT count(*)
FROM   raw.invoices;

SELECT ((SELECT count(*)
         FROM   raw.invoices) - (SELECT count(*)
                                 FROM   (SELECT   DISTINCT invoice_no,
                                                           stock_code,
                                                           description,
                                                           quantity,
                                                           invoice_date,
                                                           unit_price,
                                                           customer_id,
                                                           country
                                         FROM     raw.invoices
                                         GROUP BY invoice_no,
                                                  stock_code,
                                                  description,
                                                  quantity,
                                                  invoice_date,
                                                  unit_price,
                                                  customer_id,
                                                  country) AS t)) AS duplicate_rows; -- 34335

SELECT   stock_code,
         count(*)
FROM     raw.invoices
WHERE    stock_code NOT LIKE '[0-9][0-9][0-9][0-9][0-9]%' -- 6093
GROUP BY stock_code;