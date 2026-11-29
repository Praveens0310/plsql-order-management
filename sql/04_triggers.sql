-- 04 — Audit trigger: every order insert/update is logged.
CREATE OR REPLACE TRIGGER trg_orders_audit
AFTER INSERT OR UPDATE ON orders
FOR EACH ROW
BEGIN
    INSERT INTO order_audit (order_id, action, old_status, new_status)
    VALUES (
        :NEW.order_id,
        CASE WHEN INSERTING THEN 'INSERT' ELSE 'UPDATE' END,
        :OLD.order_status,
        :NEW.order_status
    );
END;
/
