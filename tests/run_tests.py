"""Run the PL/SQL test suite against a real Oracle database.

Connects with python-oracledb in thin mode (no Oracle client needed).
Expects Oracle Database 23ai Free — locally, or the gvenzl/oracle-free
service container in GitHub Actions (see .github/workflows/oracle-ci.yml).

Connection settings come from the environment:
    ORACLE_HOST (default localhost), ORACLE_PORT (default 1521),
    ORACLE_SERVICE (default FREEPDB1),
    ORACLE_USER (default system), ORACLE_PASSWORD (required).

What it does:
  1. Creates the schema + seed data (sql/01_schema.sql).
  2. Creates the package, trigger and scheduler job (sql/02-05).
  3. Runs assertions against the package (see CHECKS below) and prints
     PASS/FAIL per check. Exit code 0 only if every check passes.

Usage:
    ORACLE_PASSWORD=TestPass123 python3 tests/run_tests.py
"""

import datetime
import os
import sys
import time

import oracledb

BASE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FAILURES = []


def check(name, condition, detail=""):
    status = "PASS" if condition else "FAIL"
    print(f"  [{status}] {name}" + (f" — {detail}" if detail else ""))
    if not condition:
        FAILURES.append(name)


def connect():
    dsn = (f"{os.environ.get('ORACLE_HOST', 'localhost')}:"
           f"{os.environ.get('ORACLE_PORT', '1521')}/"
           f"{os.environ.get('ORACLE_SERVICE', 'FREEPDB1')}")
    last_error = None
    for attempt in range(30):  # up to ~5 minutes for the DB to come up
        try:
            conn = oracledb.connect(
                user=os.environ.get("ORACLE_USER", "system"),
                password=os.environ["ORACLE_PASSWORD"],
                dsn=dsn)
            print(f"Connected to Oracle ({dsn})")
            return conn
        except Exception as e:  # noqa: BLE001 - retry until timeout
            last_error = e
            print(f"  waiting for Oracle ({attempt + 1}/30) ...")
            time.sleep(10)
    print(f"Could not connect to Oracle: {last_error}")
    sys.exit(2)


def split_plain_sql(sql):
    """Split a plain DDL/DML script on lines ending with ';'."""
    stmts, buf = [], ""
    for line in sql.splitlines():
        buf += line + "\n"
        if line.rstrip().endswith(";"):
            stmts.append(buf)
            buf = ""
    if buf.strip():
        stmts.append(buf)
    return stmts


def run_script(conn, filename, plsql_unit=False):
    """Execute one sql/ file. PL/SQL units end with '/' on its own line."""
    path = os.path.join(BASE, "sql", filename)
    sql = open(path, encoding="utf-8").read()
    cur = conn.cursor()
    try:
        if plsql_unit:
            body = "\n".join(
                line for line in sql.splitlines()
                if line.strip() != "/")
            cur.execute(body)
        else:
            for stmt in split_plain_sql(sql):
                if stmt.strip():
                    cur.execute(stmt)
        conn.commit()
    finally:
        cur.close()
    print(f"  ran {filename}")


def expect_error(fn, code, name):
    """Run fn; PASS if it raises an Oracle error containing `code`."""
    try:
        fn()
    except oracledb.DatabaseError as e:
        message = str(e)
        check(name, code in message, f"got {message.splitlines()[0][:100]}")
        return
    check(name, False, "no error raised")


def main():
    conn = connect()
    try:
        print("== setup ==")
        run_script(conn, "01_schema.sql")
        run_script(conn, "02_pkg_order_mgmt_spec.sql", plsql_unit=True)
        run_script(conn, "03_pkg_order_mgmt_body.sql", plsql_unit=True)
        run_script(conn, "04_triggers.sql", plsql_unit=True)
        run_script(conn, "05_scheduler_job.sql", plsql_unit=True)

        print("== checks ==")
        cur = conn.cursor()

        # Seed data.
        cur.execute("SELECT COUNT(*) FROM customers")
        check("seed: 4 customers", cur.fetchone()[0] == 4)
        cur.execute("SELECT COUNT(*) FROM orders")
        check("seed: 5 orders", cur.fetchone()[0] == 5)
        cur.execute("SELECT COUNT(*) FROM order_items")
        check("seed: 8 order items", cur.fetchone()[0] == 8)

        # Functions.
        check("fn_stock_status(2) = LOW",
              cur.callfunc("pkg_order_mgmt.fn_stock_status", str, [2]) == "LOW")
        check("fn_stock_status(1) = OK",
              cur.callfunc("pkg_order_mgmt.fn_stock_status", str, [1]) == "OK")
        check("fn_stock_status(999) = UNKNOWN",
              cur.callfunc("pkg_order_mgmt.fn_stock_status", str, [999]) == "UNKNOWN")
        check("fn_order_total(1) = 130.00",
              float(cur.callfunc("pkg_order_mgmt.fn_order_total", float, [1])) == 130.00)

        # Happy path: process an order (customer 1, product 1, qty 2 @ 50.00).
        out_id = cur.var(oracledb.NUMBER)
        cur.callproc("pkg_order_mgmt.sp_process_order",
                     [1, 1, 2, 50.00, out_id])
        new_order = int(out_id.getvalue())
        check("sp_process_order created order", new_order > 5,
              f"order_id={new_order}")
        cur.execute("SELECT stock_level FROM inventory WHERE product_id = 1")
        check("stock decremented 150 -> 148",
              cur.fetchone()[0] == 148)
        check("fn_order_total(new order) = 105.00",
              float(cur.callfunc("pkg_order_mgmt.fn_order_total", float,
                                 [new_order])) == 105.00)

        # Trigger: audit rows for the new order (INSERT, then UPDATE).
        cur.execute("SELECT COUNT(*) FROM order_audit WHERE order_id = :1",
                    [new_order])
        check("trigger logged INSERT", cur.fetchone()[0] == 1)
        cur.execute("UPDATE orders SET order_status = 'Shipped' "
                    "WHERE order_id = :1", [new_order])
        conn.commit()
        cur.execute("SELECT COUNT(*) FROM order_audit WHERE order_id = :1",
                    [new_order])
        check("trigger logged UPDATE", cur.fetchone()[0] == 2)

        # Error paths — stock and data must be unchanged afterwards.
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_process_order",
                                 [1, 2, 31, 15.00, cur.var(oracledb.NUMBER)]),
            "ORA-20001", "insufficient stock -> ORA-20001")
        cur.execute("SELECT stock_level FROM inventory WHERE product_id = 2")
        check("stock unchanged after failed order", cur.fetchone()[0] == 30)
        cur.execute("SELECT COUNT(*) FROM orders")
        check("no order created by failed call", cur.fetchone()[0] == 6)
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_process_order",
                                 [1, 999, 1, 10.00, cur.var(oracledb.NUMBER)]),
            "ORA-20002", "unknown product -> ORA-20002")
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_process_order",
                                 [999, 1, 1, 50.00, cur.var(oracledb.NUMBER)]),
            "ORA-20003", "unknown customer -> ORA-20003")
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_process_order",
                                 [1, 1, 0, 50.00, cur.var(oracledb.NUMBER)]),
            "ORA-20004", "bad quantity -> ORA-20004")

        # Restock procedure.
        out_stock = cur.var(oracledb.NUMBER)
        cur.callproc("pkg_order_mgmt.sp_restock_product",
                     [2, 5, 2, out_stock])
        check("sp_restock_product 30 -> 35",
              int(out_stock.getvalue()) == 35)
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_restock_product",
                                 [99, 5, 2, cur.var(oracledb.NUMBER)]),
            "ORA-20002", "restock unknown product -> ORA-20002")
        expect_error(
            lambda: cur.callproc("pkg_order_mgmt.sp_restock_product",
                                 [2, -1, 2, cur.var(oracledb.NUMBER)]),
            "ORA-20004", "restock bad quantity -> ORA-20004")

        # Daily sales summary (idempotent MERGE).
        cur.callproc("pkg_order_mgmt.sp_daily_sales_summary",
                     [datetime.date(2024, 7, 1)])
        cur.callproc("pkg_order_mgmt.sp_daily_sales_summary",
                     [datetime.date(2024, 7, 1)])
        cur.execute("SELECT total_orders, total_units, total_revenue, "
                    "total_gross_profit FROM daily_sales_summary "
                    "WHERE summary_date = DATE '2024-07-01'")
        row = cur.fetchone()
        check("summary 2024-07-01 = 1 order, 3 units, 125.00, 75.00",
              row is not None and tuple(row) == (1, 3, 125.00, 75.00),
              f"got {row}")
        cur.callproc("pkg_order_mgmt.sp_daily_sales_summary",
                     [datetime.date(2024, 7, 5)])
        cur.execute("SELECT total_orders, total_units, total_revenue, "
                    "total_gross_profit FROM daily_sales_summary "
                    "WHERE summary_date = DATE '2024-07-05'")
        row = cur.fetchone()
        check("summary 2024-07-05 = 1 order, 1 unit, 350.00, 200.00",
              row is not None and tuple(row) == (1, 1, 350.00, 200.00),
              f"got {row}")
        cur.execute("SELECT COUNT(*) FROM daily_sales_summary")
        check("summary is idempotent (2 rows)", cur.fetchone()[0] == 2)

        # Scheduler job exists and is enabled.
        cur.execute("SELECT enabled FROM user_scheduler_jobs "
                    "WHERE job_name = 'JOB_DAILY_SALES_SUMMARY'")
        row = cur.fetchone()
        check("scheduler job JOB_DAILY_SALES_SUMMARY exists and enabled",
              row is not None and row[0] == "TRUE", f"got {row}")
        cur.close()
    finally:
        conn.close()

    print(f"\n{len(FAILURES)} check(s) failed."
          if FAILURES else "\nALL CHECKS PASSED")
    sys.exit(1 if FAILURES else 0)


if __name__ == "__main__":
    main()
