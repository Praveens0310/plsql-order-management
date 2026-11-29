-- 02 — Package specification for order management.
CREATE OR REPLACE PACKAGE pkg_order_mgmt AS
    -- Process a new order: validates stock, inserts the order + line,
    -- decrements inventory, all in one transaction.
    -- Errors: -20001 insufficient stock, -20002 unknown product,
    --         -20003 unknown customer, -20004 bad quantity.
    PROCEDURE sp_process_order(
        p_customer_id IN NUMBER,
        p_product_id  IN NUMBER,
        p_quantity    IN NUMBER,
        p_unit_price  IN NUMBER,
        p_order_id    OUT NUMBER
    );

    -- Restock a product (transactional, validated).
    -- Errors: -20002 unknown product, -20004 bad quantity.
    PROCEDURE sp_restock_product(
        p_product_id  IN NUMBER,
        p_quantity    IN NUMBER,
        p_supplier_id IN NUMBER,
        p_new_stock   OUT NUMBER
    );

    -- Build (or rebuild) the daily sales summary for one date. Idempotent.
    PROCEDURE sp_daily_sales_summary(p_summary_date IN DATE);

    -- Total for an order: lines + shipping. Returns 0 for unknown orders.
    FUNCTION fn_order_total(p_order_id IN NUMBER) RETURN NUMBER;

    -- Stock status: 'OUT', 'LOW' (< 50), 'OK', or 'UNKNOWN'.
    FUNCTION fn_stock_status(p_product_id IN NUMBER) RETURN VARCHAR2;
END pkg_order_mgmt;
/
