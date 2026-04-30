-- ORDER MANAGEMENT SYSTEM
-- Design notes:
--   - Fully normalised (3NF) — no redundant data across tables
--   - order_items acts as a junction table resolving the many-to-many
--     relationship between orders and products
--   - unit_price is stored on order_items as a snapshot — this ensures
--     historical order values stay accurate even if product prices change
--   - payments are tied to orders, not customers directly, so split
--     payments (partial pay) are supported naturally
--   - InnoDB engine is required for foreign key support in MySQL


-- Drop tables so that script can be re-run without errors

DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;

CREATE TABLE customers (
    customer_id   INT             NOT NULL AUTO_INCREMENT,
    full_name     VARCHAR(100)    NOT NULL,
    email         VARCHAR(150)    NOT NULL,
    phone         VARCHAR(20),
    created_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (customer_id), -- unique identifier for each customer
    UNIQUE KEY uq_customers_email (email) -- ensures no duplicate emails
) ENGINE=InnoDB;

CREATE TABLE products (
    product_id    INT             NOT NULL AUTO_INCREMENT,
    name          VARCHAR(150)    NOT NULL,
    category      VARCHAR(80),
    unit_price    DECIMAL(10, 2)  NOT NULL,
    stock_qty     INT             NOT NULL DEFAULT 0,
    PRIMARY KEY (product_id),
    CONSTRAINT chk_products_price CHECK (unit_price >= 0), -- price cannot be negative
    CONSTRAINT chk_products_stock CHECK (stock_qty  >= 0) -- stock quantity cannot be negative
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id      INT             NOT NULL AUTO_INCREMENT,
    customer_id   INT             NOT NULL,
    status        VARCHAR(20)     NOT NULL DEFAULT 'PENDING',
    ordered_at    DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    delivered_at  DATETIME,
    PRIMARY KEY (order_id),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id)
        REFERENCES customers(customer_id) ON DELETE RESTRICT, -- the value in orders.customer_id must already exist in customers.customer_id, cannot create an order for a customer that does not exist in the customers table. Using ON DELETE RESTRICT means that if there are orders associated with a customer, you cannot delete that customer from the customers table until all associated orders are deleted
    CONSTRAINT chk_orders_status  CHECK (status IN ('PENDING','SHIPPED','DELIVERED','CANCELLED')) -- order status must be one of the specified values to maintain consistency in the data
) ENGINE=InnoDB;

-- Junction table: resolves the many-to-many between orders and products.
-- An order can contain many products; a product can appear in many orders.
CREATE TABLE order_items (
    item_id       INT             NOT NULL AUTO_INCREMENT,
    order_id      INT             NOT NULL,
    product_id    INT             NOT NULL,
    quantity      INT             NOT NULL,
    unit_price    DECIMAL(10, 2)  NOT NULL,  -- snapshot of price at time of order to preserve historical accuracy
    PRIMARY KEY (item_id),
    CONSTRAINT fk_items_order   FOREIGN KEY (order_id)
        REFERENCES orders(order_id)    ON DELETE CASCADE, -- If an order is deleted, all its line items should be deleted too because they have no meaning without the parent order. A line item for a non-existent order is useless data.
    CONSTRAINT fk_items_product FOREIGN KEY (product_id)
        REFERENCES products(product_id) ON DELETE RESTRICT,
    CONSTRAINT chk_items_qty    CHECK (quantity > 0) -- quantity must be positive to ensure valid order items
) ENGINE=InnoDB;

CREATE TABLE payments (
    payment_id    INT             NOT NULL AUTO_INCREMENT,
    order_id      INT             NOT NULL,
    amount        DECIMAL(10, 2)  NOT NULL,
    method        VARCHAR(30),
    status        VARCHAR(20)     NOT NULL DEFAULT 'SUCCESS',
    paid_at       DATETIME        NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (payment_id),
    CONSTRAINT fk_payments_order   FOREIGN KEY (order_id)
        REFERENCES orders(order_id) ON DELETE RESTRICT,
    CONSTRAINT chk_payments_amt    CHECK (amount > 0),
    CONSTRAINT chk_payments_method CHECK (method IN ('CARD','UPI','NETBANKING','COD')),
    CONSTRAINT chk_payments_status CHECK (status IN ('SUCCESS','FAILED','REFUNDED'))
) ENGINE=InnoDB;

-- Indexes to speed up common filter/join patterns
CREATE INDEX idx_orders_customer   ON orders(customer_id);
CREATE INDEX idx_orders_status     ON orders(status);
CREATE INDEX idx_order_items_order ON order_items(order_id);
CREATE INDEX idx_order_items_prod  ON order_items(product_id);
CREATE INDEX idx_payments_order    ON payments(order_id);


-- SAMPLE DATA INSERTION

INSERT INTO customers (full_name, email, phone) VALUES
    ('Shree Mangalam',  'shree.mangalam@email.com',  '9876543210'),
    ('Phalak Taneja',   'phalak.taneja@email.com',   '9845001234'),
    ('Aman Singh',      'aman.singh@email.com',       '9711002345'),
    ('Chahak Sharma',   'chahak.sharma@email.com',    '9632100001'),
    ('Akshika Rashi',     'akshika.rashi@email.com',      '9988776655');

INSERT INTO products (name, category, unit_price, stock_qty) VALUES
    ('Wireless Keyboard',  'Electronics',  1299.00,  50),
    ('USB-C Hub',          'Electronics',   899.00,  80),
    ('Notebook A5 (Pack)', 'Stationery',    249.00, 200),
    ('Office Chair',       'Furniture',    8999.00,  15),
    ('Webcam 1080p',       'Electronics',  2499.00,  40);

-- Order distribution:
--   Shree Mangalam  : 3 orders
--   Phalak Taneja   : 3 orders
--   Aman Singh      : 2 orders
--   Chahak Sharma   : 1 order
--   Akshika Rai     : 1 order
-- Dates are spread so Query 2 (last 30 days) has something to filter
INSERT INTO orders (customer_id, status, ordered_at) VALUES
    (1, 'DELIVERED', NOW() - INTERVAL 45 DAY),  -- order 1   Shree,  older than 30 days
    (1, 'DELIVERED', NOW() - INTERVAL 10 DAY),  -- order 2   Shree,  within 30 days
    (1, 'SHIPPED',   NOW() - INTERVAL 3  DAY),  -- order 3   Shree,  within 30 days
    (2, 'DELIVERED', NOW() - INTERVAL 40 DAY),  -- order 4   Phalak, older than 30 days
    (2, 'DELIVERED', NOW() - INTERVAL 20 DAY),  -- order 5   Phalak, within 30 days
    (2, 'PENDING',   NOW() - INTERVAL 1  DAY),  -- order 6   Phalak, within 30 days
    (3, 'DELIVERED', NOW() - INTERVAL 35 DAY),  -- order 7   Aman,   older than 30 days
    (3, 'CANCELLED', NOW() - INTERVAL 8  DAY),  -- order 8   Aman,   within 30 days
    (4, 'DELIVERED', NOW() - INTERVAL 15 DAY),  -- order 9   Chahak, within 30 days
    (5, 'SHIPPED',   NOW() - INTERVAL 5  DAY);  -- order 10  Akshika,within 30 days

INSERT INTO order_items (order_id, product_id, quantity, unit_price) VALUES
    (1,  1, 1, 1299.00),  -- order 1:  Keyboard x1
    (1,  2, 2,  899.00),  -- order 1:  USB-C Hub x2
    (2,  5, 1, 2499.00),  -- order 2:  Webcam x1
    (3,  3, 4,  249.00),  -- order 3:  Notebook x4
    (4,  1, 2, 1299.00),  -- order 4:  Keyboard x2
    (4,  3, 3,  249.00),  -- order 4:  Notebook x3
    (5,  2, 1,  899.00),  -- order 5:  USB-C Hub x1
    (5,  5, 1, 2499.00),  -- order 5:  Webcam x1
    (6,  4, 1, 8999.00),  -- order 6:  Office Chair x1  (pending, no payment)
    (7,  5, 2, 2499.00),  -- order 7:  Webcam x2
    (8,  1, 1, 1299.00),  -- order 8:  Keyboard x1      (cancelled, no payment)
    (9,  3, 5,  249.00),  -- order 9:  Notebook x5
    (9,  2, 1,  899.00),  -- order 9:  USB-C Hub x1
    (10, 5, 2, 2499.00);  -- order 10: Webcam x2

-- Payments only for DELIVERED and SHIPPED orders
-- Orders 6 (PENDING) and 8 (CANCELLED) have no payment intentionally
INSERT INTO payments (order_id, amount, method, status) VALUES
    (1,  3097.00, 'CARD',       'SUCCESS'),  -- Keyboard + 2x Hub
    (2,  2499.00, 'UPI',        'SUCCESS'),  -- Webcam
    (3,   996.00, 'NETBANKING', 'SUCCESS'),  -- 4x Notebook
    (4,  3345.00, 'CARD',       'SUCCESS'),  -- 2x Keyboard + 3x Notebook
    (5,  3398.00, 'UPI',        'SUCCESS'),  -- Hub + Webcam
    (7,  4998.00, 'CARD',       'SUCCESS'),  -- 2x Webcam
    (9,  2144.00, 'UPI',        'SUCCESS'),  -- 5x Notebook + Hub
    (10, 4998.00, 'NETBANKING', 'SUCCESS');  -- 2x Webcam


-- QUERIES

-- Query 1: Top 3 customers with the highest number of orders
-- Counts ALL orders regardless of status so cancelled orders
-- Expected result: Shree (3), Phalak (3), Aman (2)

SELECT
    c.customer_id,
    c.full_name,
    c.email,
    COUNT(o.order_id)  AS total_orders
FROM customers c
JOIN orders o ON o.customer_id = c.customer_id
GROUP BY c.customer_id, c.full_name, c.email
ORDER BY total_orders DESC
LIMIT 3;

-- Query 2: Orders placed in the last 30 days
-- MySQL INTERVAL syntax: INTERVAL 30 DAY
-- Expected result: Orders 2,3,5,6,8,9,10 (orders 1,4,7 are filtered out)
-- ------------------------------------------------------------
SELECT
    o.order_id,
    c.full_name                       AS customer_name,
    o.status,
    o.ordered_at,
    SUM(oi.quantity * oi.unit_price)  AS order_value
FROM orders o
JOIN customers   c  ON c.customer_id = o.customer_id
JOIN order_items oi ON oi.order_id   = o.order_id
WHERE o.ordered_at >= NOW() - INTERVAL 30 DAY
GROUP BY o.order_id, c.full_name, o.status, o.ordered_at
ORDER BY o.ordered_at DESC;


-- Q3: Total revenue for each product
-- Only counts orders with a successful payment and cancelled or unpaid orders are excluded so the figure reflects real income.

SELECT
    p.product_id,
    p.name                             AS product_name,
    p.category,
    SUM(oi.quantity)                   AS units_sold,
    SUM(oi.quantity * oi.unit_price)   AS total_revenue
FROM products p
JOIN order_items oi  ON oi.product_id = p.product_id
JOIN orders o        ON o.order_id    = oi.order_id
JOIN payments pay    ON pay.order_id  = o.order_id
WHERE pay.status = 'SUCCESS'
GROUP BY p.product_id, p.name, p.category
ORDER BY total_revenue DESC;
