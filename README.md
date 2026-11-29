# PL/SQL Order Management

Oracle PL/SQL for the e-commerce order domain: a package with transactional
stored procedures and functions, an audit trigger, and a scheduled job —
run for real on Oracle Database 23ai Free.

## Layout

```
sql/
  01_schema.sql                 Oracle schema + seed data (same e-commerce
                                domain as the MySQL project)
  02_pkg_order_mgmt_spec.sql    package specification
  03_pkg_order_mgmt_body.sql    package body (procedures + functions)
  04_triggers.sql               audit trigger on ORDERS
  05_scheduler_job.sql          DBMS_SCHEDULER daily job
tests/
  run_tests.py                  test runner (python-oracledb, thin mode)
.github/workflows/oracle-ci.yml CI: Oracle 23ai Free + test suite
```

## What it covers

- **`pkg_order_mgmt.sp_process_order`** — validates the customer, product
  and quantity, locks the inventory row (`FOR UPDATE`), inserts the order +
  line, decrements stock, all in one transaction. Errors:
  `-20001` insufficient stock, `-20002` unknown product, `-20003` unknown
  customer, `-20004` bad quantity. Any failure rolls back.
- **`pkg_order_mgmt.sp_restock_product`** — transactional restock with
  input validation (same error codes).
- **`pkg_order_mgmt.sp_daily_sales_summary`** — idempotent daily summary
  via `MERGE` (re-running a date updates it instead of duplicating it).
- **`fn_order_total`** — order total: lines + shipping.
  **`fn_stock_status`** — `OUT` / `LOW` (< 50) / `OK` / `UNKNOWN`.
- **`trg_orders_audit`** — every order INSERT/UPDATE writes an audit row.
- **`JOB_DAILY_SALES_SUMMARY`** — `DBMS_SCHEDULER` job, daily 01:00,
  summarising yesterday (same job family as the scheduled ETL in the
  `etl-environment-migration` repo).

## Verified run (29 Nov 2026)

Executed on **Oracle Database 23ai Free** (`gvenzl/oracle-free:23`) in
GitHub Actions — see the
[oracle-ci workflow](../../actions/workflows/oracle-ci.yml).

`tests/run_tests.py` — **ALL CHECKS PASSED** (25 checks), including:

- Seed data: 4 customers, 5 orders, 8 order items.
- Happy path: `sp_process_order` creates the order, stock 150 → 148,
  order total 105.00, audit rows for INSERT and UPDATE.
- Error paths: insufficient stock (`ORA-20001`), unknown product
  (`ORA-20002`), unknown customer (`ORA-20003`), bad quantity (`ORA-20004`)
  — stock and order counts unchanged after each failure.
- Restock: 30 → 35, with both error paths raising the right codes.
- Daily summary: 2024-07-01 = 1 order, 3 units, 125.00 revenue, 75.00
  profit; 2024-07-05 = 1 order, 1 unit, 350.00, 200.00; re-running a date
  does not duplicate rows.
- Scheduler job `JOB_DAILY_SALES_SUMMARY` exists and is enabled.

Run it yourself (needs an Oracle instance):

```bash
pip install oracledb
ORACLE_PASSWORD=<password> python3 tests/run_tests.py
# ORACLE_HOST / ORACLE_PORT / ORACLE_SERVICE / ORACLE_USER also supported.
```

## Honest limits

- This was **not run on a local Oracle install** — Oracle Database Free
  needs ~2 GB of RAM and a multi-GB download, and this VM has neither to
  spare. It was executed on the real Oracle engine in CI instead; the
  workflow log is the evidence.
- `sqlglot` cannot parse PL/SQL package bodies, triggers or
  `DBMS_SCHEDULER` calls, so there is no local parse check — the CI run is
  the check.
- The seed data is a small demo set (5 orders); the procedures are written
  against the real tables and would behave the same at larger volumes.
