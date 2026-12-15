USE DaybookDB;


GO
IF OBJECT_ID('mart.dim_date', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.dim_date (
            date_key     INT          PRIMARY KEY,
            full_date    DATE         NOT NULL UNIQUE,
            year         SMALLINT     NOT NULL,
            quarter      TINYINT      NOT NULL,
            month        TINYINT      NOT NULL,
            day_of_month TINYINT      NOT NULL,
            day_of_week  TINYINT      NOT NULL,
            month_name   VARCHAR (15) NOT NULL,
            day_name     VARCHAR (15) NOT NULL,
            is_weekend   BIT          NOT NULL
        );
    END


GO
IF object_ID('mart.dim_customer', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.dim_customer (
            customer_id      INT            PRIMARY KEY,
            primary_country  NVARCHAR (100) NOT NULL,
            first_order_date DATE           NULL,
            last_order_date  DATE           NULL,
            updated_at       DATETIME2      DEFAULT sysutcdatetime() NOT NULL
        );
    END


GO
IF object_id('mart.dim_product', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.dim_product (
            stock_code         VARCHAR (20)   PRIMARY KEY,
            description        NVARCHAR (255) NOT NULL,
            is_non_product_fee BIT            DEFAULT 0 NOT NULL,
            updated_at         DATETIME2      DEFAULT sysutcdatetime() NOT NULL
        );
    END


GO
IF object_id('mart.fact_sales', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.fact_sales (
            sales_id    INT             IDENTITY (1, 1) PRIMARY KEY,
            raw_id      INT             NOT NULL UNIQUE,
            batch_id    INT             NOT NULL,
            invoice_no  VARCHAR (20)    NOT NULL,
            date_key    INT             NOT NULL,
            invoice_ts  DATETIME2 (0)   NOT NULL,
            customer_id INT             NOT NULL,
            stock_code  VARCHAR (20)    NOT NULL,
            quantity    INT             NOT NULL CHECK (quantity > 0),
            unit_price  DECIMAL (12, 2) NOT NULL CHECK (unit_price > 0),
            line_total  AS              CAST (quantity * unit_price AS DECIMAL (14, 2)) PERSISTED,
            FOREIGN KEY (raw_id) REFERENCES raw.invoices (raw_id),
            FOREIGN KEY (batch_id) REFERENCES meta.pipeline_runs (batch_id),
            FOREIGN KEY (date_key) REFERENCES mart.dim_date (date_key),
            FOREIGN KEY (customer_id) REFERENCES mart.dim_customer (customer_id),
            FOREIGN KEY (stock_code) REFERENCES mart.dim_product (stock_code)
        );
    END


GO
IF object_id('mart.fact_cancellations', 'U') IS NULL
    BEGIN
        CREATE TABLE mart.fact_cancellations (
            cancellation_id INT             IDENTITY (1, 1) PRIMARY KEY,
            raw_id          INT             NOT NULL UNIQUE,
            batch_id        INT             NOT NULL,
            invoice_no      VARCHAR (20)    NOT NULL,
            date_key        INT             NOT NULL,
            invoice_ts      DATETIME2 (0)   NOT NULL,
            customer_id     INT             NOT NULL,
            stock_code      VARCHAR (20)    NOT NULL,
            quantity        INT             NOT NULL CHECK (quantity < 0),
            unit_price      DECIMAL (12, 2) NOT NULL CHECK (unit_price > 0),
            line_total      AS              CAST (quantity * unit_price AS DECIMAL (14, 2)) PERSISTED,
            FOREIGN KEY (raw_id) REFERENCES raw.invoices (raw_id),
            FOREIGN KEY (batch_id) REFERENCES meta.pipeline_runs (batch_id),
            FOREIGN KEY (date_key) REFERENCES mart.dim_date (date_key),
            FOREIGN KEY (customer_id) REFERENCES mart.dim_customer (customer_id),
            FOREIGN KEY (stock_code) REFERENCES mart.dim_product (stock_code)
        );
    END


GO