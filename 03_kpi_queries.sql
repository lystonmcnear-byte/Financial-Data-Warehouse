-- ============================================================
-- FINANCIAL DATA WAREHOUSE — KPI Queries
-- ============================================================
-- 10 production-grade analytical queries demonstrating:
-- Window functions, CTEs, aggregations, cohort analysis,
-- rolling metrics, and portfolio risk segmentation
-- ============================================================


-- ============================================================
-- QUERY 1: Monthly Loan Origination Dashboard
-- ── Volume, average loan size, and weighted avg interest rate
--    by month, with month-over-month growth rate
-- ============================================================
WITH monthly_originations AS (
    SELECT
        d.year,
        d.month_number,
        d.month_name,
        COUNT(*)                            AS loan_count,
        SUM(l.loan_amount)                  AS total_volume,
        AVG(l.loan_amount)                  AS avg_loan_size,
        -- Weighted average interest rate
        SUM(l.loan_amount * l.interest_rate)
            / NULLIF(SUM(l.loan_amount), 0) AS wtd_avg_rate
    FROM fact_loans l
    JOIN dim_date d ON l.origination_date_key = d.date_key
    GROUP BY d.year, d.month_number, d.month_name
)
SELECT
    year,
    month_name,
    loan_count,
    ROUND(total_volume, 2)                                    AS total_volume,
    ROUND(avg_loan_size, 2)                                   AS avg_loan_size,
    ROUND(wtd_avg_rate, 2)                                    AS wtd_avg_rate_pct,
    -- Month-over-month volume growth
    ROUND(
        (total_volume - LAG(total_volume) OVER (ORDER BY year, month_number))
        / NULLIF(LAG(total_volume) OVER (ORDER BY year, month_number), 0) * 100
    , 1)                                                       AS mom_growth_pct
FROM monthly_originations
ORDER BY year, month_number;


-- ============================================================
-- QUERY 2: Default Rate by Customer Segment & Product Type
-- ── Core credit risk KPI — tracks where losses concentrate
-- ============================================================
SELECT
    c.customer_segment,
    p.product_type,
    COUNT(l.loan_key)                                        AS total_loans,
    SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1 ELSE 0 END)
                                                             AS defaults,
    ROUND(
        SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1.0 ELSE 0 END)
        / NULLIF(COUNT(l.loan_key), 0) * 100
    , 1)                                                     AS default_rate_pct,
    ROUND(SUM(l.loan_amount), 2)                             AS total_exposure,
    ROUND(AVG(l.interest_rate), 2)                           AS avg_interest_rate,
    ROUND(AVG(c.credit_score), 0)                            AS avg_credit_score
FROM fact_loans l
JOIN dim_customer c ON l.customer_key = c.customer_key
JOIN dim_product  p ON l.product_key  = p.product_key
GROUP BY c.customer_segment, p.product_type
ORDER BY default_rate_pct DESC;


-- ============================================================
-- QUERY 3: Portfolio at Risk (PAR) — Delinquency Aging Buckets
-- ── Standard banking metric: 30/60/90+ days past due
-- ============================================================
SELECT
    CASE
        WHEN l.days_past_due = 0            THEN '0 - Current'
        WHEN l.days_past_due BETWEEN 1 AND 30  THEN '1-30 DPD'
        WHEN l.days_past_due BETWEEN 31 AND 60 THEN '31-60 DPD'
        WHEN l.days_past_due BETWEEN 61 AND 90 THEN '61-90 DPD'
        ELSE '90+ DPD'
    END                                         AS aging_bucket,
    COUNT(*)                                    AS loan_count,
    ROUND(SUM(l.loan_amount), 2)                AS outstanding_balance,
    ROUND(
        SUM(l.loan_amount)
        / SUM(SUM(l.loan_amount)) OVER () * 100
    , 1)                                        AS pct_of_portfolio,
    ROUND(AVG(l.interest_rate), 2)              AS avg_rate,
    ROUND(AVG(c.credit_score), 0)               AS avg_credit_score
FROM fact_loans l
JOIN dim_customer c ON l.customer_key = c.customer_key
WHERE l.loan_status NOT IN ('Paid Off','Charged Off')
GROUP BY aging_bucket
ORDER BY MIN(l.days_past_due);


-- ============================================================
-- QUERY 4: Net Loss Analysis — Loss Given Default (LGD)
-- ── Quantifies actual losses after recovery on defaulted loans
-- ============================================================
SELECT
    p.product_type,
    c.customer_segment,
    COUNT(df.default_key)                           AS default_count,
    ROUND(SUM(df.outstanding_balance), 2)           AS total_outstanding,
    ROUND(SUM(df.loss_given_default), 2)            AS total_lgd,
    ROUND(SUM(df.recovery_amount), 2)               AS total_recovered,
    ROUND(SUM(df.net_loss), 2)                      AS total_net_loss,
    -- Recovery rate
    ROUND(
        SUM(df.recovery_amount)
        / NULLIF(SUM(df.outstanding_balance), 0) * 100
    , 1)                                            AS recovery_rate_pct,
    -- Loss severity (net loss as % of outstanding)
    ROUND(
        SUM(df.net_loss)
        / NULLIF(SUM(df.outstanding_balance), 0) * 100
    , 1)                                            AS loss_severity_pct,
    ROUND(AVG(df.days_to_default), 0)               AS avg_days_to_default
FROM fact_defaults df
JOIN fact_loans    l  ON df.loan_key     = l.loan_key
JOIN dim_customer  c  ON df.customer_key = c.customer_key
JOIN dim_product   p  ON l.product_key   = p.product_key
GROUP BY p.product_type, c.customer_segment
ORDER BY total_net_loss DESC;


-- ============================================================
-- QUERY 5: Customer Lifetime Value & Revenue Ranking
-- ── Ranks customers by total interest revenue generated
--    using window functions for percentile ranking
-- ============================================================
WITH customer_revenue AS (
    SELECT
        c.customer_key,
        c.first_name || ' ' || c.last_name          AS customer_name,
        c.customer_segment,
        c.credit_score,
        COUNT(l.loan_key)                            AS loan_count,
        ROUND(SUM(l.loan_amount), 2)                 AS total_borrowed,
        ROUND(SUM(l.total_interest), 2)              AS total_interest_revenue,
        ROUND(SUM(l.origination_fee), 2)             AS total_fees,
        ROUND(SUM(l.total_interest + l.origination_fee), 2) AS total_revenue
    FROM dim_customer c
    JOIN fact_loans   l ON c.customer_key = l.customer_key
    GROUP BY c.customer_key, customer_name, c.customer_segment, c.credit_score
)
SELECT
    customer_name,
    customer_segment,
    credit_score,
    loan_count,
    total_borrowed,
    total_interest_revenue,
    total_fees,
    total_revenue,
    -- Revenue rank within segment
    RANK() OVER (
        PARTITION BY customer_segment
        ORDER BY total_revenue DESC
    )                                                AS rank_in_segment,
    -- Overall percentile
    ROUND(
        PERCENT_RANK() OVER (ORDER BY total_revenue) * 100
    , 1)                                             AS revenue_percentile
FROM customer_revenue
ORDER BY total_revenue DESC;


-- ============================================================
-- QUERY 6: Branch Performance Scorecard
-- ── Compares branches on volume, quality, and default rates
-- ============================================================
SELECT
    b.branch_name,
    b.region,
    b.branch_type,
    COUNT(l.loan_key)                                    AS loan_count,
    ROUND(SUM(l.loan_amount), 2)                         AS total_volume,
    ROUND(AVG(l.loan_amount), 2)                         AS avg_loan_size,
    ROUND(AVG(l.interest_rate), 2)                       AS avg_rate,
    ROUND(AVG(c.credit_score), 0)                        AS avg_credit_score,
    SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1 ELSE 0 END)
                                                         AS defaults,
    ROUND(
        SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1.0 ELSE 0 END)
        / NULLIF(COUNT(l.loan_key), 0) * 100
    , 1)                                                 AS default_rate_pct,
    -- Volume rank within region
    RANK() OVER (
        PARTITION BY b.region
        ORDER BY SUM(l.loan_amount) DESC
    )                                                    AS volume_rank_in_region
FROM fact_loans   l
JOIN dim_branch   b ON l.branch_key   = b.branch_key
JOIN dim_customer c ON l.customer_key = c.customer_key
GROUP BY b.branch_name, b.region, b.branch_type, b.branch_key
ORDER BY total_volume DESC;


-- ============================================================
-- QUERY 7: Payment Behavior Cohort Analysis
-- ── Groups borrowers by origination quarter and tracks
--    their on-time payment rate over time
-- ============================================================
WITH payment_summary AS (
    SELECT
        d_orig.fiscal_quarter                              AS origination_cohort,
        COUNT(DISTINCT p.loan_key)                         AS loans_with_payments,
        COUNT(p.payment_key)                               AS total_payments,
        SUM(CASE WHEN p.payment_status = 'On-time' THEN 1 ELSE 0 END)
                                                           AS on_time_count,
        SUM(CASE WHEN p.payment_status = 'Late'    THEN 1 ELSE 0 END)
                                                           AS late_count,
        SUM(CASE WHEN p.payment_status = 'Returned' THEN 1 ELSE 0 END)
                                                           AS returned_count,
        ROUND(SUM(p.payment_amount), 2)                    AS total_collected,
        ROUND(SUM(p.principal_paid), 2)                    AS total_principal,
        ROUND(SUM(p.interest_paid), 2)                     AS total_interest
    FROM fact_payments p
    JOIN fact_loans    l      ON p.loan_key          = l.loan_key
    JOIN dim_date      d_orig ON l.origination_date_key = d_orig.date_key
    GROUP BY d_orig.fiscal_quarter
)
SELECT
    origination_cohort,
    loans_with_payments,
    total_payments,
    on_time_count,
    late_count,
    returned_count,
    ROUND(on_time_count * 100.0 / NULLIF(total_payments, 0), 1) AS on_time_rate_pct,
    total_collected,
    total_principal,
    total_interest
FROM payment_summary
ORDER BY origination_cohort;


-- ============================================================
-- QUERY 8: Credit Score Band Risk Analysis
-- ── Segments portfolio into FICO bands and compares
--    default rates, average rates, and loss exposure
-- ============================================================
SELECT
    CASE
        WHEN l.credit_score_at_origination >= 800 THEN '800+ Exceptional'
        WHEN l.credit_score_at_origination >= 740 THEN '740-799 Very Good'
        WHEN l.credit_score_at_origination >= 670 THEN '670-739 Good'
        WHEN l.credit_score_at_origination >= 580 THEN '580-669 Fair'
        ELSE                                           'Below 580 Poor'
    END                                                AS fico_band,
    COUNT(*)                                           AS loan_count,
    ROUND(AVG(l.loan_amount), 2)                       AS avg_loan_amount,
    ROUND(AVG(l.interest_rate), 2)                     AS avg_interest_rate,
    ROUND(SUM(l.loan_amount), 2)                       AS total_exposure,
    SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1 ELSE 0 END)
                                                       AS default_count,
    ROUND(
        SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1.0 ELSE 0 END)
        / NULLIF(COUNT(*), 0) * 100
    , 1)                                               AS default_rate_pct,
    -- Expected loss = exposure × default_rate × avg_loss_severity (70%)
    ROUND(
        SUM(l.loan_amount) *
        SUM(CASE WHEN l.loan_status IN ('Default','Charged Off') THEN 1.0 ELSE 0 END)
        / NULLIF(COUNT(*), 0) * 0.70
    , 2)                                               AS expected_loss_estimate
FROM fact_loans l
GROUP BY fico_band
ORDER BY MIN(l.credit_score_at_origination) DESC;


-- ============================================================
-- QUERY 9: Running Balance & Cumulative Payments Per Loan
-- ── Uses window functions to show payment amortization
--    trajectory for each loan over time
-- ============================================================
SELECT
    l.loan_id,
    c.first_name || ' ' || c.last_name          AS customer_name,
    d.full_date                                  AS payment_date,
    p.payment_amount,
    p.principal_paid,
    p.interest_paid,
    p.remaining_balance,
    p.payment_status,
    -- Running totals per loan
    SUM(p.principal_paid) OVER (
        PARTITION BY p.loan_key
        ORDER BY d.full_date
    )                                            AS cumulative_principal_paid,
    SUM(p.interest_paid) OVER (
        PARTITION BY p.loan_key
        ORDER BY d.full_date
    )                                            AS cumulative_interest_paid,
    -- Payment sequence number
    ROW_NUMBER() OVER (
        PARTITION BY p.loan_key
        ORDER BY d.full_date
    )                                            AS payment_number,
    -- Percent of loan paid off
    ROUND(
        (l.loan_amount - p.remaining_balance)
        / NULLIF(l.loan_amount, 0) * 100
    , 1)                                         AS pct_paid_off
FROM fact_payments p
JOIN fact_loans    l ON p.loan_key        = l.loan_key
JOIN dim_customer  c ON l.customer_key    = c.customer_key
JOIN dim_date      d ON p.payment_date_key = d.date_key
ORDER BY l.loan_id, d.full_date;


-- ============================================================
-- QUERY 10: Executive Portfolio Summary Dashboard
-- ── Single-query C-suite KPI snapshot
-- ============================================================
WITH portfolio AS (
    SELECT
        COUNT(*)                                            AS total_loans,
        ROUND(SUM(loan_amount), 2)                          AS total_portfolio_value,
        ROUND(AVG(loan_amount), 2)                          AS avg_loan_size,
        ROUND(AVG(interest_rate), 2)                        AS avg_interest_rate,
        ROUND(AVG(CAST(credit_score_at_origination AS FLOAT)), 0)
                                                            AS avg_credit_score,
        SUM(CASE WHEN loan_status = 'Current'    THEN 1 ELSE 0 END) AS current_count,
        SUM(CASE WHEN loan_status = 'Late'       THEN 1 ELSE 0 END) AS late_count,
        SUM(CASE WHEN loan_status IN ('Default','Charged Off') THEN 1 ELSE 0 END)
                                                            AS default_count,
        SUM(CASE WHEN loan_status = 'Paid Off'   THEN 1 ELSE 0 END) AS paid_off_count,
        ROUND(SUM(CASE WHEN loan_status IN ('Default','Charged Off')
                       THEN loan_amount ELSE 0 END), 2)     AS at_risk_exposure
    FROM fact_loans
),
loss_summary AS (
    SELECT
        ROUND(SUM(net_loss), 2)                             AS total_net_losses,
        ROUND(AVG(recovery_amount / NULLIF(outstanding_balance,0)) * 100, 1)
                                                            AS avg_recovery_rate_pct
    FROM fact_defaults
)
SELECT
    p.total_loans,
    p.total_portfolio_value,
    p.avg_loan_size,
    p.avg_interest_rate                                     AS avg_rate_pct,
    p.avg_credit_score,
    p.current_count,
    p.late_count,
    p.default_count,
    p.paid_off_count,
    ROUND(p.default_count * 100.0 / NULLIF(p.total_loans,0), 1)
                                                            AS default_rate_pct,
    p.at_risk_exposure,
    l.total_net_losses,
    l.avg_recovery_rate_pct,
    -- Net interest margin estimate
    ROUND(p.total_portfolio_value * p.avg_interest_rate / 100, 2)
                                                            AS annual_interest_revenue_est
FROM portfolio p, loss_summary l;
