-- 01 — Schema + seed data (Oracle Database 23ai Free).
-- Same e-commerce domain as the MySQL project
-- (github.com/Praveens0310/E-commerce_Sales_and_Inventory_Tracking-MySQL),
-- ported to Oracle types (NUMBER / VARCHAR2 / DATE, IDENTITY columns).

CREATE TABLE customers (
    customer_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    first_name VARCHAR2(100) NOT NULL,
    last_name VARCHAR2(100) NOT NULL,
    email VARCHAR2(150) UNIQUE NOT NULL,
    registration_date DATE NOT NULL,
    customer_segment VARCHAR2(50)
);

CREATE TABLE products (
    product_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR2(200) NOT NULL,
    category VARCHAR2(100) NOT NULL,
    price NUMBER(10, 2) NOT NULL,
    cost NUMBER(10, 2) NOT NULL
);

CREATE TABLE suppliers (
    supplier_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    name VARCHAR2(150) NOT NULL,
    contact_email VARCHAR2(150)
);

CREATE TABLE inventory (
    inventory_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    product_id NUMBER NOT NULL,
    supplier_id NUMBER,
    stock_level NUMBER NOT NULL,
    last_restock_date DATE,
    CONSTRAINT fk_inv_product FOREIGN KEY (product_id)
        REFERENCES products (product_id),
    CONSTRAINT fk_inv_supplier FOREIGN KEY (supplier_id)
        REFERENCES suppliers (supplier_id)
);

CREATE TABLE orders (
    order_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    customer_id NUMBER NOT NULL,
    order_date DATE NOT NULL,
    shipping_cost NUMBER(10, 2),
    order_status VARCHAR2(50),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES customers (customer_id)
);

CREATE TABLE order_items (
    order_item_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id NUMBER NOT NULL,
    product_id NUMBER NOT NULL,
    quantity NUMBER NOT NULL,
    unit_price_paid NUMBER(10, 2) NOT NULL,
    CONSTRAINT fk_items_order FOREIGN KEY (order_id)
        REFERENCES orders (order_id),
    CONSTRAINT fk_items_product FOREIGN KEY (product_id)
        REFERENCES products (product_id)
);

CREATE TABLE daily_sales_summary (
    summary_date DATE PRIMARY KEY,
    total_orders NUMBER NOT NULL,
    total_units NUMBER NOT NULL,
    total_revenue NUMBER(12, 2) NOT NULL,
    total_gross_profit NUMBER(12, 2) NOT NULL
);

CREATE TABLE order_audit (
    audit_id NUMBER GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    order_id NUMBER NOT NULL,
    action VARCHAR2(10) NOT NULL,
    changed_at TIMESTAMP DEFAULT SYSTIMESTAMP,
    old_status VARCHAR2(50),
    new_status VARCHAR2(50)
);

-- Seed data (same rows as the MySQL project).
INSERT INTO customers (first_name, last_name, email, registration_date, customer_segment)
VALUES ('Jordan', 'Lee', 'jordan.lee@example.com', DATE '2024-05-01', 'Retail');
INSERT INTO customers (first_name, last_name, email, registration_date, customer_segment)
VALUES ('Taylor', 'Swift', 'taylor.s@example.com', DATE '2024-05-15', 'VIP');
INSERT INTO customers (first_name, last_name, email, registration_date, customer_segment)
VALUES ('Alex', 'Chen', 'alex.c@example.com', DATE '2024-06-01', 'Retail');
INSERT INTO customers (first_name, last_name, email, registration_date, customer_segment)
VALUES ('Maria', 'Gomez', 'maria.g@example.com', DATE '2024-06-20', 'Wholesale');

INSERT INTO suppliers (name, contact_email) VALUES ('Global Supply Co.', 'supply@global.com');
INSERT INTO suppliers (name, contact_email) VALUES ('Local Goods Inc.', 'contact@localgoods.com');

INSERT INTO products (name, category, price, cost)
VALUES ('Wireless Mouse Pro', 'Electronics', 50.00, 20.00);
INSERT INTO products (name, category, price, cost)
VALUES ('Organic Coffee Beans', 'Food & Beverage', 15.00, 5.00);
INSERT INTO products (name, category, price, cost)
VALUES ('Ergonomic Chair', 'Furniture', 350.00, 150.00);
INSERT INTO products (name, category, price, cost)
VALUES ('Cotton T-Shirt', 'Apparel', 25.00, 10.00);

INSERT INTO inventory (product_id, supplier_id, stock_level, last_restock_date)
VALUES (1, 1, 150, DATE '2024-07-01');
INSERT INTO inventory (product_id, supplier_id, stock_level, last_restock_date)
VALUES (2, 2, 30, DATE '2024-07-10');
INSERT INTO inventory (product_id, supplier_id, stock_level, last_restock_date)
VALUES (3, 1, 50, DATE '2024-06-25');
INSERT INTO inventory (product_id, supplier_id, stock_level, last_restock_date)
VALUES (4, 2, 200, DATE '2024-07-05');

INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
VALUES (1, TIMESTAMP '2024-07-01 10:00:00', 5.00, 'Shipped');
INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
VALUES (2, TIMESTAMP '2024-07-05 14:30:00', 0.00, 'Shipped');
INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
VALUES (3, TIMESTAMP '2024-07-10 09:00:00', 5.00, 'Shipped');
INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
VALUES (4, TIMESTAMP '2024-08-01 11:00:00', 15.00, 'Pending');
INSERT INTO orders (customer_id, order_date, shipping_cost, order_status)
VALUES (2, TIMESTAMP '2024-07-20 16:00:00', 0.00, 'Shipped');

INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (1, 1, 2, 50.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (1, 4, 1, 25.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (2, 3, 1, 350.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (3, 2, 5, 15.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (4, 1, 10, 45.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (4, 4, 5, 20.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (5, 1, 1, 50.00);
INSERT INTO order_items (order_id, product_id, quantity, unit_price_paid)
VALUES (5, 4, 3, 25.00);

COMMIT;
