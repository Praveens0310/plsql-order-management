-- 03 — Package body for order management.
CREATE OR REPLACE PACKAGE BODY pkg_order_mgmt AS

    PROCEDURE sp_process_order(
        p_customer_id IN NUMBER,
        p_product_id  IN NUMBER,
        p_quantity    IN NUMBER,
        p_unit_price  IN NUMBER,
        p_order_id    OUT NUMBER
    ) IS
        v_stock NUMBER;
        v_customer_count NUMBER;
    BEGIN
        IF p_quantity <= 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'Quantity must be positive');
        END IF;

        SELECT COUNT(*) INTO v_customer_count
        FROM customers
        WHERE customer_id = p_customer_id;
        IF v_customer_count = 0 THEN
            RAISE_APPLICATION_ERROR(-20003, 'Customer not found');
        END IF;

        BEGIN
            SELECT stock_level INTO v_stock
            FROM inventory
            WHERE product_id = p_product_id
            FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20002,
                    'Product not found in inventory');
        END;

        IF v_stock < p_quantity THEN
            RAISE_APPLICATION_ERROR(-20001, 'Insufficient stock');
        END IF;

        INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
        VALUES (p_customer_id, SYSDATE, 5.00, 'Pending')
        RETURNING order_id INTO p_order_id;

        INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
        VALUES (p_order_id, p_product_id, p_quantity, p_unit_price);

        UPDATE inventory
        SET stock_level = stock_level - p_quantity
        WHERE product_id = p_product_id;

        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END sp_process_order;

    PROCEDURE sp_restock_product(
        p_product_id  IN NUMBER,
        p_quantity    IN NUMBER,
        p_supplier_id IN NUMBER,
        p_new_stock   OUT NUMBER
    ) IS
        v_stock NUMBER;
    BEGIN
        IF p_quantity <= 0 THEN
            RAISE_APPLICATION_ERROR(-20004, 'Quantity must be positive');
        END IF;

        BEGIN
            SELECT stock_level INTO v_stock
            FROM inventory
            WHERE product_id = p_product_id
            FOR UPDATE;
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE_APPLICATION_ERROR(-20002,
                    'Product not found in inventory');
        END;

        UPDATE inventory
        SET stock_level = stock_level + p_quantity,
            supplier_id = p_supplier_id,
            last_restock_date = TRUNC(SYSDATE)
        WHERE product_id = p_product_id;

        p_new_stock := v_stock + p_quantity;
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END sp_restock_product;

    PROCEDURE sp_daily_sales_summary(p_summary_date IN DATE) IS
    BEGIN
        MERGE INTO daily_sales_summary d
        USING (
            SELECT TRUNC(o.order_date) AS summary_date,
                   COUNT(DISTINCT o.order_id) AS total_orders,
                   SUM(oi.quantity) AS total_units,
                   SUM(oi.quantity * oi.unit_price_paid) AS total_revenue,
                   SUM(oi.quantity * (oi.unit_price_paid - p.cost))
                       AS total_gross_profit
            FROM orders o
            JOIN order_items oi ON oi.order_id = o.order_id
            JOIN products p ON p.product_id = oi.product_id
            WHERE o.order_status = 'Shipped'
              AND TRUNC(o.order_date) = TRUNC(p_summary_date)
            GROUP BY TRUNC(o.order_date)
        ) s
        ON (d.summary_date = s.summary_date)
        WHEN MATCHED THEN UPDATE SET
            d.total_orders = s.total_orders,
            d.total_units = s.total_units,
            d.total_revenue = s.total_revenue,
            d.total_gross_profit = s.total_gross_profit
        WHEN NOT MATCHED THEN INSERT
            (summary_date, total_orders, total_units,
             total_revenue, total_gross_profit)
        VALUES
            (s.summary_date, s.total_orders, s.total_units,
             s.total_revenue, s.total_gross_profit);
        COMMIT;
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END sp_daily_sales_summary;

    FUNCTION fn_order_total(p_order_id IN NUMBER) RETURN NUMBER IS
        v_total NUMBER;
    BEGIN
        SELECT NVL(SUM(oi.quantity * oi.unit_price_paid), 0)
               + NVL(MAX(o.shipping_cost), 0)
        INTO v_total
        FROM orders o
        LEFT JOIN order_items oi ON oi.order_id = o.order_id
        WHERE o.order_id = p_order_id;
        RETURN v_total;
    END fn_order_total;

    FUNCTION fn_stock_status(p_product_id IN NUMBER) RETURN VARCHAR2 IS
        v_stock NUMBER;
    BEGIN
        SELECT stock_level INTO v_stock
        FROM inventory
        WHERE product_id = p_product_id;
        IF v_stock <= 0 THEN
            RETURN 'OUT';
        ELSIF v_stock < 50 THEN
            RETURN 'LOW';
        ELSE
            RETURN 'OK';
        END IF;
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RETURN 'UNKNOWN';
    END fn_stock_status;

END pkg_order_mgmt;
/
