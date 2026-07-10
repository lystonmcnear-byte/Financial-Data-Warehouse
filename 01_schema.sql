-- ============================================================
-- FINANCIAL DATA WAREHOUSE — Star Schema
-- ============================================================
-- Architecture: Kimball-style dimensional model
-- Fact tables:  fact_loans, fact_payments, fact_defaults
-- Dim tables:   dim_customer, dim_product, dim_date, dim_branch
-- ============================================================

-- ── Drop existing tables (safe re-run) ──────────────────────
DROP TABLE IF EXISTS fact_defaults;
DROP TABLE IF EXISTS fact_payments;
DROP TABLE IF EXISTS fact_loans;
DROP TABLE IF EXISTS dim_date;
DROP TABLE IF EXISTS dim_customer;
DROP TABLE IF EXISTS dim_product;
DROP TABLE IF EXISTS dim_branch;

-- ============================================================
-- DIMENSION TABLES
-- ============================================================

CREATE TABLE dim_customer (
    customer_key      INTEGER PRIMARY KEY,
    customer_id       VARCHAR(12) NOT NULL UNIQUE,
    first_name        VARCHAR(50),
    last_name         VARCHAR(50),
    date_of_birth     DATE,
    credit_score      INTEGER CHECK (credit_score BETWEEN 300 AND 850),
    annual_income     DECIMAL(12,2),
    employment_status VARCHAR(30),  -- 'Employed', 'Self-employed', 'Retired', 'Unemployed'
    state             VARCHAR(2),
    zip_code          VARCHAR(5),
    customer_segment  VARCHAR(20),  -- 'Prime', 'Near-prime', 'Subprime'
    acquisition_date  DATE,
    is_active         BOOLEAN DEFAULT TRUE
);

CREATE TABLE dim_product (
    product_key       INTEGER PRIMARY KEY,
    product_id        VARCHAR(10) NOT NULL UNIQUE,
    product_name      VARCHAR(100),
    product_type      VARCHAR(50),  -- 'Personal Loan', 'Auto Loan', 'Mortgage', 'HELOC'
    interest_rate_min DECIMAL(5,2),
    interest_rate_max DECIMAL(5,2),
    term_months_min   INTEGER,
    term_months_max   INTEGER,
    max_loan_amount   DECIMAL(12,2),
    is_secured        BOOLEAN,
    collateral_type   VARCHAR(50)   -- 'Vehicle', 'Real Estate', NULL
);

CREATE TABLE dim_date (
    date_key          INTEGER PRIMARY KEY,  -- YYYYMMDD format
    full_date         DATE NOT NULL UNIQUE,
    day_of_week       INTEGER,  -- 1=Monday … 7=Sunday
    day_name          VARCHAR(10),
    day_of_month      INTEGER,
    day_of_year       INTEGER,
    week_of_year      INTEGER,
    month_number      INTEGER,
    month_name        VARCHAR(10),
    quarter           INTEGER,
    year              INTEGER,
    is_weekend        BOOLEAN,
    is_holiday        BOOLEAN DEFAULT FALSE,
    fiscal_quarter    VARCHAR(6)  -- e.g. 'FY24Q1'
);

CREATE TABLE dim_branch (
    branch_key        INTEGER PRIMARY KEY,
    branch_id         VARCHAR(8) NOT NULL UNIQUE,
    branch_name       VARCHAR(100),
    city              VARCHAR(50),
    state             VARCHAR(2),
    region            VARCHAR(20),  -- 'Northeast', 'Southeast', 'Midwest', 'West'
    branch_type       VARCHAR(20),  -- 'Physical', 'Digital', 'Partner'
    opened_date       DATE,
    is_active         BOOLEAN DEFAULT TRUE
);

-- ============================================================
-- FACT TABLES
-- ============================================================

CREATE TABLE fact_loans (
    loan_key              INTEGER PRIMARY KEY,
    loan_id               VARCHAR(12) NOT NULL UNIQUE,

    -- Foreign keys to dimensions
    customer_key          INTEGER REFERENCES dim_customer(customer_key),
    product_key           INTEGER REFERENCES dim_product(product_key),
    origination_date_key  INTEGER REFERENCES dim_date(date_key),
    branch_key            INTEGER REFERENCES dim_branch(branch_key),

    -- Loan measures
    loan_amount           DECIMAL(12,2) NOT NULL,
    interest_rate         DECIMAL(5,2)  NOT NULL,
    term_months           INTEGER       NOT NULL,
    monthly_payment       DECIMAL(10,2),
    total_interest        DECIMAL(12,2),
    origination_fee       DECIMAL(8,2),
    debt_to_income_ratio  DECIMAL(5,2),

    -- Status
    loan_status           VARCHAR(20),  -- 'Current', 'Late', 'Default', 'Paid Off', 'Charged Off'
    days_past_due         INTEGER DEFAULT 0,

    -- Derived
    credit_score_at_origination INTEGER,
    loan_to_value_ratio   DECIMAL(5,2)  -- for secured loans
);

CREATE TABLE fact_payments (
    payment_key       INTEGER PRIMARY KEY,
    loan_key          INTEGER REFERENCES fact_loans(loan_key),
    customer_key      INTEGER REFERENCES dim_customer(customer_key),
    payment_date_key  INTEGER REFERENCES dim_date(date_key),

    -- Payment measures
    payment_amount    DECIMAL(10,2) NOT NULL,
    principal_paid    DECIMAL(10,2),
    interest_paid     DECIMAL(10,2),
    fees_paid         DECIMAL(8,2)  DEFAULT 0,
    remaining_balance DECIMAL(12,2),

    -- Status
    payment_method    VARCHAR(20),  -- 'ACH', 'Check', 'Wire', 'Card'
    payment_status    VARCHAR(20),  -- 'On-time', 'Late', 'Partial', 'Returned'
    days_late         INTEGER DEFAULT 0
);

CREATE TABLE fact_defaults (
    default_key         INTEGER PRIMARY KEY,
    loan_key            INTEGER REFERENCES fact_loans(loan_key),
    customer_key        INTEGER REFERENCES dim_customer(customer_key),
    default_date_key    INTEGER REFERENCES dim_date(date_key),

    -- Default measures
    outstanding_balance DECIMAL(12,2),
    loss_given_default  DECIMAL(12,2),  -- amount not expected to be recovered
    recovery_amount     DECIMAL(12,2)   DEFAULT 0,
    net_loss            DECIMAL(12,2),

    -- Classification
    default_reason      VARCHAR(50),  -- 'Job Loss', 'Medical', 'Divorce', 'Over-leveraged'
    days_to_default     INTEGER,       -- days from origination to default
    collection_status   VARCHAR(30)    -- 'In Collection', 'Settled', 'Written Off'
);

-- ============================================================
-- INDEXES (for query performance)
-- ============================================================
CREATE INDEX idx_loans_customer    ON fact_loans(customer_key);
CREATE INDEX idx_loans_product     ON fact_loans(product_key);
CREATE INDEX idx_loans_date        ON fact_loans(origination_date_key);
CREATE INDEX idx_loans_status      ON fact_loans(loan_status);
CREATE INDEX idx_payments_loan     ON fact_payments(loan_key);
CREATE INDEX idx_payments_date     ON fact_payments(payment_date_key);
CREATE INDEX idx_defaults_loan     ON fact_defaults(loan_key);
CREATE INDEX idx_defaults_date     ON fact_defaults(default_date_key);
CREATE INDEX idx_customer_segment  ON dim_customer(customer_segment);
CREATE INDEX idx_date_yearmonth    ON dim_date(year, month_number);
