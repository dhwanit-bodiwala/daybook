USE DaybookDB;


GO
IF object_id('meta.pipeline_runs', 'U') IS NULL
    BEGIN
        CREATE TABLE meta.pipeline_runs (
            batch_id               INT            IDENTITY (1, 1) PRIMARY KEY,
            source_file            NVARCHAR (255) NOT NULL,
            file_hash              CHAR (64)      NULL,
            status                 NVARCHAR (255) CHECK (status IN (
                                                      'running',
                                                      'completed',
                                                      'failed'
                                                  )) NOT NULL,
            raw_row_count          INT            NULL,
            sales_row_count        INT            NULL,
            cancellation_row_count INT            NULL,
            quarantine_row_count   INT            NULL,
            started_at             DATETIME2      DEFAULT SYSUTCDATETIME() NOT NULL,
            completed_at           DATETIME2      NULL
        );
    END


GO
IF OBJECT_ID('raw.invoices', 'U') IS NULL
    BEGIN
        CREATE TABLE raw.invoices (
            raw_id       INT            IDENTITY (1, 1) PRIMARY KEY,
            batch_id     INT            NOT NULL,
            invoice_no   NVARCHAR (50)  NULL,
            stock_code   NVARCHAR (50)  NULL,
            description  NVARCHAR (255) NULL,
            quantity     NVARCHAR (50)  NULL,
            invoice_date NVARCHAR (50)  NULL,
            unit_price   NVARCHAR (50)  NULL,
            customer_id  NVARCHAR (50)  NULL,
            country      NVARCHAR (100) NULL,
            ingested_at  DATETIME2      DEFAULT SYSUTCDATETIME() NOT NULL,
            FOREIGN KEY (batch_id) REFERENCES meta.pipeline_runs (batch_id)
        );
    END


GO