-- ============================================================
-- FINANCIAL DATA WAREHOUSE — Reusable Views
-- ============================================================
-- Pre-built views for common reporting needs
-- These can be queried directly from BI tools (Tableau, PowerBI)
-- ============================================================

-- ── View 1: Active loan portfolio snapshot ──────────────────
CREATE VIEW v_active_portfolio AS
SELECT
    l.loan_id,
    c.first_name || ' ' || c.last_name    AS customer_name,
    c.customer_segment,
    c.credit_score,
    c.state,
    p.product_name,
    p.product_type,
    b.branch_name,
    b.region,
    d.full_date                            AS origination_date,
    d.fiscal_quarter                       AS origination_quarter,
    l.loan_amount,
    l.interest_rate,
    l.term_months,
    l.monthly_payment,
    l.total_interest,
    l.loan_status,
    l.days_past_due,
    l.debt_to_income_ratio
FROM fact_loans   l
JOIN dim_customer c ON l.customer_key        = c.customer_key
JOIN dim_product  p ON l.product_key         = p.product_key
JOIN dim_branch   b ON l.branch_key          = b.branch_key
JOIN dim_date     d ON l.origination_date_key = d.date_key
WHERE l.loan_status NOT IN ('Paid Off', 'Charged Off');

-- ── View 2: Default loss register ───────────────────────────
CREATE VIEW v_default_register AS
SELECT
    l.loan_id,
    c.first_name || ' ' || c.last_name    AS customer_name,
    c.customer_segment,
    p.product_type,
    b.branch_name,
    d_def.full_date                        AS default_date,
    d_orig.full_date                       AS origination_date,
    df.days_to_default,
    df.outstanding_balance,
    df.loss_given_default,
    df.recovery_amount,
    df.net_loss,
    df.default_reason,
    df.collection_status,
    ROUND(df.recovery_amount / NULLIF(df.outstanding_balance,0) * 100, 1)
                                           AS recovery_rate_pct
FROM fact_defaults df
JOIN fact_loans    l      ON df.loan_key     = l.loan_key
JOIN dim_customer  c      ON df.customer_key = c.customer_key
JOIN dim_product   p      ON l.product_key   = p.product_key
JOIN dim_branch    b      ON l.branch_key    = b.branch_key
JOIN dim_date      d_def  ON df.default_date_key    = d_def.date_key
JOIN dim_date      d_orig ON l.origination_date_key = d_orig.date_key;

-- ── View 3: Monthly KPI summary (for dashboards) ────────────
CREATE VIEW v_monthly_kpis AS
SELECT
    d.year,
    d.month_number,
    d.month_name,
    d.fiscal_quarter,
    COUNT(l.loan_key)                      AS originations,
    ROUND(SUM(l.loan_amount), 2)           AS origination_volume,
    ROUND(AVG(l.interest_rate), 2)         AS avg_rate,
    ROUND(AVG(c.credit_score), 0)          AS avg_fico,
    SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1 ELSE 0 END)
                                           AS new_defaults
FROM fact_loans   l
JOIN dim_date     d ON l.origination_date_key = d.date_key
JOIN dim_customer c ON l.customer_key         = c.customer_key
GROUP BY d.year, d.month_number, d.month_name, d.fiscal_quarter;
