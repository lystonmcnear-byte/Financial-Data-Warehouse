# Financial Data Warehouse

A production-grade SQL data warehouse for a consumer lending company — built on Kimball-style dimensional modeling with a star schema, realistic seed data, 10 analytical KPI queries, and reusable views.

## Schema design

```
                    ┌─────────────┐
                    │  dim_date   │
                    └──────┬──────┘
                           │
┌──────────────┐    ┌──────┴───────┐    ┌───────────────┐
│ dim_customer ├────┤  fact_loans  ├────┤  dim_product  │
└──────────────┘    └──────┬───────┘    └───────────────┘
                           │
                    ┌──────┴──────┐
                    │ dim_branch  │
                    └─────────────┘
                           │
             ┌─────────────┼─────────────┐
             │             │             │
      ┌──────┴──────┐ ┌────┴─────┐ ┌────┴──────────┐
      │fact_payments│ │          │ │ fact_defaults  │
      └─────────────┘ └──────────┘ └───────────────┘
```

### Tables

| Table | Type | Description |
|-------|------|-------------|
| `dim_customer` | Dimension | 20 borrowers with credit profiles |
| `dim_product` | Dimension | 10 loan products across 4 types |
| `dim_date` | Dimension | Date spine 2022–2024 with fiscal calendar |
| `dim_branch` | Dimension | 10 branches across 4 regions |
| `fact_loans` | Fact | 25 loan originations with full attributes |
| `fact_payments` | Fact | 25 payments with amortization detail |
| `fact_defaults` | Fact | 5 defaulted loans with loss metrics |

## Files

| File | Description |
|------|-------------|
| `01_schema.sql` | DDL — creates all tables, constraints, and indexes |
| `02_seed_data.sql` | Inserts realistic sample data across all tables |
| `03_kpi_queries.sql` | 10 analytical queries for business reporting |
| `04_views.sql` | 3 reusable views for BI tool integration |

## KPI queries included

1. **Monthly origination dashboard** — volume, avg size, weighted avg rate, MoM growth
2. **Default rate by segment & product** — where losses concentrate
3. **Portfolio at risk (PAR)** — delinquency aging buckets (30/60/90+ DPD)
4. **Net loss analysis** — LGD, recovery rate, loss severity by product
5. **Customer lifetime value** — revenue ranking with window function percentiles
6. **Branch performance scorecard** — volume, quality, and default rate by branch
7. **Cohort payment analysis** — on-time rate by origination quarter
8. **FICO band risk segmentation** — default rates and expected loss by credit tier
9. **Running balance & amortization** — cumulative payments per loan via window functions
10. **Executive portfolio summary** — single-query C-suite KPI snapshot

## SQL features demonstrated

- **Window functions**: `RANK()`, `PERCENT_RANK()`, `LAG()`, `ROW_NUMBER()`, `SUM() OVER()`
- **CTEs**: Multi-step analytical pipelines with `WITH` clauses
- **Aggregations**: `GROUP BY` with `HAVING`, conditional aggregation with `CASE WHEN`
- **Joins**: Multi-table star schema joins across facts and dimensions
- **NULL handling**: `NULLIF()` to prevent division-by-zero errors
- **Indexes**: Strategic indexing for query performance

## How to run

Compatible with **PostgreSQL**, **SQLite**, **MySQL** (minor syntax adjustments), and **DuckDB**.

```bash
# PostgreSQL
psql -U postgres -d mydb -f 01_schema.sql
psql -U postgres -d mydb -f 02_seed_data.sql
psql -U postgres -d mydb -f 03_kpi_queries.sql
psql -U postgres -d mydb -f 04_views.sql

# SQLite
sqlite3 warehouse.db < 01_schema.sql
sqlite3 warehouse.db < 02_seed_data.sql
sqlite3 warehouse.db < 03_kpi_queries.sql

# DuckDB (recommended for fast local analytics)
duckdb warehouse.ddb < 01_schema.sql
duckdb warehouse.ddb < 02_seed_data.sql
```

## Resume description

> **Financial Data Warehouse** | [GitHub]
> Kimball-style star schema data warehouse for a consumer lending company. Designed 3 fact tables (loans, payments, defaults) and 4 dimension tables. Includes 10 production-grade analytical SQL queries covering default rate analysis, cohort tracking, portfolio-at-risk aging, customer LTV ranking, and executive KPI dashboards — demonstrating window functions, CTEs, conditional aggregation, and multi-table joins.
