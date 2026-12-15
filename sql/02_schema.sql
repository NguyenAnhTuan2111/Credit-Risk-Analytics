SET XACT_ABORT ON;
BEGIN TRANSACTION;
IF OBJECT_ID(N'dbo.dim_customer', N'U') IS NULL
CREATE TABLE dbo.dim_customer (
    customer_id BIGINT NOT NULL CONSTRAINT PK_dim_customer PRIMARY KEY,
    sex_code BIGINT NOT NULL, education_code BIGINT NOT NULL,
    marriage_code BIGINT NOT NULL, age BIGINT NOT NULL,
    sex_group NVARCHAR(50) NOT NULL, education_group NVARCHAR(50) NOT NULL,
    marriage_group NVARCHAR(50) NOT NULL
);
IF OBJECT_ID(N'dbo.dim_month', N'U') IS NULL
CREATE TABLE dbo.dim_month (
    reporting_month DATE NOT NULL CONSTRAINT PK_dim_month PRIMARY KEY
);
IF OBJECT_ID(N'dbo.fact_monthly_credit_card', N'U') IS NULL
CREATE TABLE dbo.fact_monthly_credit_card (
    customer_id BIGINT NOT NULL, reporting_month DATE NOT NULL,
    credit_limit BIGINT NOT NULL, bill_amount BIGINT NOT NULL,
    payment_amount BIGINT NOT NULL, raw_repayment_status BIGINT NOT NULL,
    CONSTRAINT PK_fact_monthly PRIMARY KEY (customer_id, reporting_month),
    CONSTRAINT FK_monthly_customer FOREIGN KEY (customer_id) REFERENCES dbo.dim_customer(customer_id),
    CONSTRAINT FK_monthly_month FOREIGN KEY (reporting_month) REFERENCES dbo.dim_month(reporting_month)
);
IF OBJECT_ID(N'dbo.fact_payment_outcome', N'U') IS NULL
CREATE TABLE dbo.fact_payment_outcome (
    customer_id BIGINT NOT NULL CONSTRAINT PK_fact_outcome PRIMARY KEY,
    default_next_month TINYINT NOT NULL CONSTRAINT CK_outcome_binary CHECK (default_next_month IN (0,1)),
    CONSTRAINT FK_outcome_customer FOREIGN KEY (customer_id) REFERENCES dbo.dim_customer(customer_id)
);
COMMIT TRANSACTION;
