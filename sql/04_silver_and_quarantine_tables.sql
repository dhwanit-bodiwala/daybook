USE DaybookDB;


GO
IF OBJECT_ID('quarantine.rejected_invoices', 'U') IS NULL
    BEGIN
        CREATE TABLE quarantine.rejected_invoices (
            quarantine_id       INT           IDENTITY (1, 1) PRIMARY KEY,
            raw_id              INT           NOT NULL UNIQUE,
            batch_id            INT           NOT NULL,
            failure_reason      VARCHAR (50)  NOT NULL,
            all_failure_reasons VARCHAR (255) NOT NULL,
            quarantined_at      DATETIME2     DEFAULT SYSUTCDATETIME() NOT NULL,
            FOREIGN KEY (raw_id) REFERENCES raw.invoices (raw_id),
            FOREIGN KEY (batch_id) REFERENCES meta.pipeline_runs (batch_id)
        );
    END


GO
IF object_id('clean.invoices', 'U') IS NULL
    BEGIN
        CREATE TABLE clean.invoices (
            clean_id        INT             IDENTITY (1, 1) PRIMARY KEY,
            raw_id          INT             NOT NULL UNIQUE,
            batch_id        INT             NOT NULL,
            invoice_no      VARCHAR (20)    NOT NULL,
            stock_code      VARCHAR (20)    NOT NULL,
            description     NVARCHAR (255)  NULL,
            quantity        INT             NOT NULL,
            invoice_date    DATETIME2 (0)   NOT NULL,
            unit_price      DECIMAL (12, 2) NOT NULL CHECK (unit_price > 0),
            customer_id     INT             NOT NULL,
            country         NVARCHAR (100)  NOT NULL,
            is_cancellation BIT             NOT NULL,
            cleaned_at      DATETIME2       DEFAULT sysutcdatetime() NOT NULL,
            CHECK ((is_cancellation = 0
                    AND quantity > 0)
                   OR (is_cancellation = 1
                       AND quantity < 0)),
            FOREIGN KEY (raw_id) REFERENCES raw.invoices (raw_id),
            FOREIGN KEY (batch_id) REFERENCES meta.pipeline_runs (batch_id)
        );
    END


GO