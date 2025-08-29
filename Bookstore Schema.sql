-- ===============================================
-- ONLINE BOOKSTORE DATABASE SCHEMA
-- COMP214 Term Project
-- ===============================================

-- ===============================================
-- 1. DROP EXISTING OBJECTS (for clean setup)
-- ===============================================

DROP TABLE order_items CASCADE CONSTRAINTS;
DROP TABLE reviews CASCADE CONSTRAINTS;
DROP TABLE orders CASCADE CONSTRAINTS;
DROP TABLE books CASCADE CONSTRAINTS;
DROP TABLE customers CASCADE CONSTRAINTS;
DROP TABLE categories CASCADE CONSTRAINTS;
DROP TABLE order_status CASCADE CONSTRAINTS;
DROP TABLE inventory_audit CASCADE CONSTRAINTS;
DROP TABLE customer_audit CASCADE CONSTRAINTS;

DROP SEQUENCE customer_seq;
DROP SEQUENCE book_seq;
DROP SEQUENCE order_seq;
DROP SEQUENCE order_item_seq;
DROP SEQUENCE review_seq;
DROP SEQUENCE category_seq;
DROP SEQUENCE audit_seq;

-- ===============================================
-- 2. CREATE SEQUENCES
-- ===============================================
CREATE SEQUENCE customer_seq START WITH 1001 INCREMENT BY 1;
CREATE SEQUENCE book_seq START WITH 2001 INCREMENT BY 1;
CREATE SEQUENCE order_seq START WITH 3001 INCREMENT BY 1;
CREATE SEQUENCE order_item_seq START WITH 4001 INCREMENT BY 1;
CREATE SEQUENCE review_seq START WITH 5001 INCREMENT BY 1;
CREATE SEQUENCE category_seq START WITH 1 INCREMENT BY 1;
CREATE SEQUENCE audit_seq START WITH 1 INCREMENT BY 1;

-- ===============================================
-- 3. CREATE LOOKUP/REFERENCE TABLES
-- ===============================================

-- Categories lookup table
CREATE TABLE categories (
  category_id NUMBER PRIMARY KEY,
  category_name VARCHAR2(50) NOT NULL UNIQUE,
  description VARCHAR2(200),
  -- created_date DATE DEFAULT SYSDATE,
  created_at DATE DEFAULT SYSDATE,
  updated_at DATE DEFAULT SYSDATE
);

-- Order status lookup table
CREATE TABLE order_status (
    status_id NUMBER PRIMARY KEY,
    status_name VARCHAR2(30) NOT NULL UNIQUE,
    description VARCHAR2(100),
    is_active CHAR(1) DEFAULT 'Y' CHECK (is_active IN ('Y', 'N'))
);

-- ===============================================
-- 4. CREATE MAIN DATA TABLES
-- ===============================================

-- Customers table
CREATE TABLE customers (
    customer_id NUMBER PRIMARY KEY,
    first_name VARCHAR2(50) NOT NULL,
    last_name VARCHAR2(50) NOT NULL,
    email VARCHAR2(100) NOT NULL UNIQUE,
    phone VARCHAR2(20),
    address VARCHAR2(200),
    city VARCHAR2(50),
    postal_code VARCHAR2(10),
    registration_date DATE DEFAULT SYSDATE,
    last_order_date DATE,
    total_spent NUMBER(10,2) DEFAULT 0,
    is_active CHAR(1) DEFAULT 'Y' CHECK (is_active IN ('Y', 'N')),
    CONSTRAINT email_format CHECK (email LIKE '%@%.%')
);

-- Books table
CREATE TABLE books (
    book_id NUMBER PRIMARY KEY,
    title VARCHAR2(200) NOT NULL,
    author VARCHAR2(100) NOT NULL,
    isbn VARCHAR2(20) UNIQUE,
    price NUMBER(8,2) NOT NULL CHECK (price > 0),
    stock_quantity NUMBER DEFAULT 0 CHECK (stock_quantity >= 0),
    category_id NUMBER,
    publication_year NUMBER(4),
    publisher VARCHAR2(100),
    pages NUMBER,
    description CLOB,
    average_rating NUMBER(3,2) DEFAULT 0 CHECK (average_rating BETWEEN 0 AND 5),
    total_reviews NUMBER DEFAULT 0,
    date_added DATE DEFAULT SYSDATE,
    is_active CHAR(1) DEFAULT 'Y' CHECK (is_active IN ('Y', 'N')),
    CONSTRAINT fk_books_category FOREIGN KEY (category_id) REFERENCES categories(category_id)
);

-- Orders table
CREATE TABLE orders (
    order_id NUMBER PRIMARY KEY,
    customer_id NUMBER NOT NULL,
    order_date DATE DEFAULT SYSDATE,
    subtotal NUMBER(10,2) DEFAULT 0,
    tax_amount NUMBER(8,2) DEFAULT 0,
    shipping_cost NUMBER(8,2) DEFAULT 0,
    total_amount NUMBER(10,2) DEFAULT 0,
    status_id NUMBER DEFAULT 1,
    shipping_address VARCHAR2(300),
    payment_method VARCHAR2(50),
    notes VARCHAR2(500),
    CONSTRAINT fk_orders_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT fk_orders_status FOREIGN KEY (status_id) REFERENCES order_status(status_id),
    CONSTRAINT positive_amounts CHECK (subtotal >= 0 AND tax_amount >= 0 AND shipping_cost >= 0 AND total_amount >= 0)
);

-- Order items table
CREATE TABLE order_items (
    order_item_id NUMBER PRIMARY KEY,
    order_id NUMBER NOT NULL,
    book_id NUMBER NOT NULL,
    quantity NUMBER NOT NULL CHECK (quantity > 0),
    unit_price NUMBER(8,2) NOT NULL CHECK (unit_price > 0),
    line_total NUMBER(10,2) GENERATED ALWAYS AS (quantity * unit_price),
    CONSTRAINT fk_order_items_order FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE,
    CONSTRAINT fk_order_items_book FOREIGN KEY (book_id) REFERENCES books(book_id),
    CONSTRAINT unique_order_book UNIQUE (order_id, book_id)
);

-- Reviews table
CREATE TABLE reviews (
    review_id NUMBER PRIMARY KEY,
    book_id NUMBER NOT NULL,
    customer_id NUMBER NOT NULL,
    rating NUMBER(1) NOT NULL CHECK (rating BETWEEN 1 AND 5),
    review_title VARCHAR2(100),
    review_text CLOB,
    review_date DATE DEFAULT SYSDATE,
    is_verified CHAR(1) DEFAULT 'N' CHECK (is_verified IN ('Y', 'N')),
    helpful_votes NUMBER DEFAULT 0,
    CONSTRAINT fk_reviews_book FOREIGN KEY (book_id) REFERENCES books(book_id) ON DELETE CASCADE,
    CONSTRAINT fk_reviews_customer FOREIGN KEY (customer_id) REFERENCES customers(customer_id),
    CONSTRAINT unique_customer_book_review UNIQUE (book_id, customer_id)
);

-- ===============================================
-- 5. CREATE AUDIT/LOG TABLES
-- ===============================================

-- Inventory audit table
CREATE TABLE inventory_audit (
    audit_id NUMBER PRIMARY KEY,
    book_id NUMBER NOT NULL,
    old_quantity NUMBER,
    new_quantity NUMBER,
    quantity_change NUMBER,
    change_reason VARCHAR2(100),
    changed_by VARCHAR2(50) DEFAULT USER,
    change_date DATE DEFAULT SYSDATE,
    CONSTRAINT fk_inventory_audit_book FOREIGN KEY (book_id) REFERENCES books(book_id)
);

-- Customer audit table  
CREATE TABLE customer_audit (
    audit_id NUMBER PRIMARY KEY,
    customer_id NUMBER NOT NULL,
    action_type VARCHAR2(20) NOT NULL, -- INSERT, UPDATE, DELETE
    old_total_spent NUMBER(10,2),
    new_total_spent NUMBER(10,2),
    changed_by VARCHAR2(50) DEFAULT USER,
    change_date DATE DEFAULT SYSDATE,
    CONSTRAINT fk_customer_audit FOREIGN KEY (customer_id) REFERENCES customers(customer_id)
);

-- ===============================================
-- 6. CREATE INDEXES
-- ===============================================

-- Index for book title searches (frequently searched)
CREATE INDEX idx_books_title ON books(UPPER(title));

-- Index for customer order lookups (frequently searched)
CREATE INDEX idx_orders_customer_date ON orders(customer_id, order_date DESC);

-- Index for book author searches
CREATE INDEX idx_books_author ON books(UPPER(author));

-- Index for book category lookups
CREATE INDEX idx_books_category ON books(category_id);

-- Index for reviews by book
CREATE INDEX idx_reviews_book ON reviews(book_id, review_date DESC);

-- ===============================================
-- 7. INSERT SAMPLE DATA
-- ===============================================

-- Insert order status data
INSERT INTO order_status VALUES (1, 'PENDING', 'Order placed, awaiting processing', 'Y');
INSERT INTO order_status VALUES (2, 'PROCESSING', 'Order is being prepared', 'Y');
INSERT INTO order_status VALUES (3, 'SHIPPED', 'Order has been shipped', 'Y');
INSERT INTO order_status VALUES (4, 'DELIVERED', 'Order delivered successfully', 'Y');
INSERT INTO order_status VALUES (5, 'CANCELLED', 'Order was cancelled', 'Y');
INSERT INTO order_status VALUES (6, 'RETURNED', 'Order was returned', 'Y');

-- Insert categories data
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Fiction', 'Fictional literature and novels');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Non-Fiction', 'Educational and informational books');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Science Fiction', 'Science fiction and fantasy novels');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Mystery', 'Mystery and thriller books');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Romance', 'Romance novels');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Biography', 'Biographies and memoirs');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Technology', 'Computer science and technology books');
INSERT INTO categories (category_id, category_name, description)
VALUES (category_seq.NEXTVAL, 'Business', 'Business and economics books');

-- Insert sample customers (15 records)
INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'John', 'Smith', 'john.smith@email.com', '416-555-0101', '123 Main St', 'Toronto', 'M5V2T6');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Sarah', 'Johnson', 'sarah.j@email.com', '905-555-0102', '456 Oak Ave', 'Mississauga', 'L5B1M2');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Michael', 'Brown', 'mbrown@email.com', '647-555-0103', '789 Pine Rd', 'Toronto', 'M4B1Y7');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Emily', 'Davis', 'emily.davis@email.com', '416-555-0104', '321 Elm St', 'Toronto', 'M6K2H8');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'David', 'Wilson', 'dwilson@email.com', '905-555-0105', '654 Maple Dr', 'Brampton', 'L6P1A3');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Lisa', 'Anderson', 'lisa.a@email.com', '647-555-0106', '987 Cedar Ln', 'Toronto', 'M5R3K9');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Robert', 'Taylor', 'rtaylor@email.com', '416-555-0107', '147 Birch Ave', 'Toronto', 'M4E2L6');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Jennifer', 'Martinez', 'jmartinez@email.com', '905-555-0108', '258 Spruce St', 'Oakville', 'L6H4R2');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Christopher', 'Garcia', 'cgarcia@email.com', '647-555-0109', '369 Willow Rd', 'Toronto', 'M6R1B4');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Amanda', 'Rodriguez', 'arodriguez@email.com', '416-555-0110', '741 Poplar Dr', 'Toronto', 'M8V3N7');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Matthew', 'Lee', 'mlee@email.com', '905-555-0111', '852 Ash St', 'Markham', 'L3T2G5');

INSERT INTO customers (customer_id, first_name, last_name, email, phone, address, city, postal_code)
VALUES (customer_seq.NEXTVAL, 'Jessica', 'Walker', 'jwalker@email.com', '647-555-0112', '963 Cherry Ave', 'Toronto', 'M5T1X8');

-- Insert sample books (15 records across different categories)
INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'The Great Adventure', 'Jane Author', '978-1234567890', 24.99, 50, 1, 2023, 'Fiction Press', 320);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Learning Database Design', 'Dr. Tech Expert', '978-1234567891', 89.99, 25, 7, 2024, 'Tech Publications', 450);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Space Odyssey 2024', 'Sci Fi Writer', '978-1234567892', 19.99, 35, 3, 2023, 'Future Books', 380);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'The Missing Clue', 'Mystery Master', '978-1234567893', 16.99, 40, 4, 2023, 'Thriller House', 280);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Love in the City', 'Romance Writer', '978-1234567894', 14.99, 60, 5, 2024, 'Heart Publications', 250);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Business Strategy Guide', 'MBA Author', '978-1234567895', 45.99, 30, 8, 2023, 'Business Books Inc', 400);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Famous Leader Biography', 'Historian', '978-1234567896', 32.99, 20, 6, 2024, 'Biography Press', 520);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Python Programming Basics', 'Code Master', '978-1234567897', 59.99, 45, 7, 2024, 'Programming Co', 350);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'The Time Traveler', 'Adventure Author', '978-1234567898', 22.99, 55, 3, 2023, 'Adventure Books', 300);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Modern Art History', 'Art Critic', '978-1234567899', 39.99, 25, 2, 2024, 'Art Press', 480);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Detective Stories Collection', 'Crime Writer', '978-1234567800', 18.99, 42, 4, 2023, 'Mystery Co', 310);

INSERT INTO books (book_id, title, author, isbn, price, stock_quantity, category_id, publication_year, publisher, pages)
VALUES (book_seq.NEXTVAL, 'Web Development Complete', 'Web Expert', '978-1234567801', 75.99, 28, 7, 2024, 'Web Books', 600);

-- Commit the data
COMMIT;

-- ===============================================
-- 8. CREATE TRIGGERS
-- ===============================================

-- Trigger 1: Auto-update book stock and log inventory changes
CREATE OR REPLACE TRIGGER trg_update_book_stock
    AFTER INSERT OR UPDATE ON order_items
    FOR EACH ROW
DECLARE
    v_old_stock NUMBER;
    v_new_stock NUMBER;
BEGIN
    -- Get current stock
    SELECT stock_quantity INTO v_old_stock 
    FROM books WHERE book_id = :NEW.book_id;
    
    -- Calculate new stock (subtract ordered quantity)
    v_new_stock := v_old_stock - :NEW.quantity;
    
    -- Update book stock
    UPDATE books 
    SET stock_quantity = v_new_stock
    WHERE book_id = :NEW.book_id;
    
    -- Log the inventory change
    INSERT INTO inventory_audit (audit_id, book_id, old_quantity, new_quantity, 
                                quantity_change, change_reason)
    VALUES (audit_seq.NEXTVAL, :NEW.book_id, v_old_stock, v_new_stock, 
            -:NEW.quantity, 'Order placed - Order ID: ' || :NEW.order_id);
            
EXCEPTION
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20001, 'Error updating book stock: ' || SQLERRM);
END;
/

-- Trigger 2: Auto-calculate order totals and update customer info
CREATE OR REPLACE TRIGGER trg_calculate_order_totals
FOR INSERT OR UPDATE OR DELETE ON order_items
COMPOUND TRIGGER
    
    -- A PL/SQL table to temporarily store the order_ids that have changed
    TYPE t_order_id_list IS TABLE OF orders.order_id%TYPE INDEX BY BINARY_INTEGER;
    v_order_ids t_order_id_list;
    
    -- AFTER EACH ROW section: Collect the relevant order_id
    AFTER EACH ROW IS
    BEGIN
        -- Add the order_id of the affected row to our list
        v_order_ids(:NEW.order_id) := :NEW.order_id;
    END AFTER EACH ROW;

    -- AFTER STATEMENT section: Process the collected data
    -- This section runs once, after all row-level operations are complete.
    AFTER STATEMENT IS
        v_subtotal      NUMBER;
        v_tax_rate      NUMBER := 0.13;
        v_shipping_cost NUMBER := 9.99;
        v_tax_amount    NUMBER;
        v_total_amount  NUMBER;
        v_customer_id   NUMBER;
    BEGIN
        -- Loop through the unique order IDs we collected
        FOR i IN v_order_ids.FIRST..v_order_ids.LAST LOOP
            -- Get the customer ID for the current order
            SELECT customer_id INTO v_customer_id
            FROM orders WHERE order_id = v_order_ids(i);
            
            -- Recalculate the subtotal for the order (now that the table is not mutating)
            SELECT NVL(SUM(quantity * unit_price), 0) INTO v_subtotal
            FROM order_items WHERE order_id = v_order_ids(i);
            
            -- Calculate tax and total
            v_tax_amount := v_subtotal * v_tax_rate;
            v_total_amount := v_subtotal + v_tax_amount + v_shipping_cost;
            
            -- Update the order totals
            UPDATE orders  
            SET subtotal = v_subtotal,
                tax_amount = v_tax_amount,
                shipping_cost = v_shipping_cost,
                total_amount = v_total_amount
            WHERE order_id = v_order_ids(i);
            
            -- Update customer's last order date and total spent
            UPDATE customers  
            SET last_order_date = SYSDATE,
                total_spent = (SELECT NVL(SUM(total_amount), 0)
                               FROM orders
                               WHERE customer_id = v_customer_id
                               AND status_id != 5)
            WHERE customer_id = v_customer_id;
        END LOOP;
        
    EXCEPTION
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20002, 'Error calculating order totals: ' || SQLERRM);
    END AFTER STATEMENT;
END;
/


-- Trigger 3: Update book average rating when reviews are added/updated
CREATE OR REPLACE TRIGGER trg_update_book_rating
    AFTER INSERT OR UPDATE OR DELETE ON reviews
    FOR EACH ROW
DECLARE
    v_book_id NUMBER;
    v_new_sum_rating NUMBER;
    v_new_count_reviews NUMBER;
BEGIN
    -- Determine which book to update
    v_book_id := COALESCE(:NEW.book_id, :OLD.book_id);

    -- Get the current average rating and total reviews from the books table
    SELECT NVL(average_rating, 0) * NVL(total_reviews, 0), NVL(total_reviews, 0)
    INTO v_new_sum_rating, v_new_count_reviews
    FROM books
    WHERE book_id = v_book_id;

    -- Adjust the total sum and count based on the DML operation
    IF INSERTING THEN
        v_new_sum_rating := v_new_sum_rating + :NEW.rating;
        v_new_count_reviews := v_new_count_reviews + 1;
    ELSIF UPDATING THEN
        v_new_sum_rating := v_new_sum_rating - :OLD.rating + :NEW.rating;
    ELSIF DELETING THEN
        v_new_sum_rating := v_new_sum_rating - :OLD.rating;
        v_new_count_reviews := v_new_count_reviews - 1;
    END IF;

    -- Update book's rating information
    UPDATE books
    SET average_rating = CASE
                           WHEN v_new_count_reviews > 0
                           THEN ROUND(v_new_sum_rating / v_new_count_reviews, 2)
                           ELSE 0
                         END,
        total_reviews = v_new_count_reviews
    WHERE book_id = v_book_id;

EXCEPTION
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20003, 'Error updating book rating: ' || SQLERRM);
END;
/



-- ===============================================
-- 9. CREATE STORED PROCEDURES
-- ===============================================

-- Procedure 1: Place a complete order
CREATE OR REPLACE PROCEDURE place_order (
    p_customer_id IN NUMBER,
    p_book_id IN NUMBER,
    p_quantity IN NUMBER,
    p_shipping_address IN VARCHAR2 DEFAULT NULL,
    p_payment_method IN VARCHAR2 DEFAULT 'CREDIT_CARD',
    p_order_id OUT NUMBER
) IS
    v_book_price books.price%TYPE;
    v_stock_available books.stock_quantity%TYPE;
    v_customer_exists NUMBER;
    
    -- Exception declarations
    insufficient_stock EXCEPTION;
    customer_not_found EXCEPTION;
    book_not_found EXCEPTION;
    
BEGIN
    -- Validate customer exists
    SELECT COUNT(*) INTO v_customer_exists 
    FROM customers WHERE customer_id = p_customer_id AND is_active = 'Y';
    
    IF v_customer_exists = 0 THEN
        RAISE customer_not_found;
    END IF;
    
    -- Check if book exists and get details
    BEGIN
        SELECT price, stock_quantity 
        INTO v_book_price, v_stock_available
        FROM books 
        WHERE book_id = p_book_id AND is_active = 'Y';
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE book_not_found;
    END;
    
    -- Check stock availability
    IF v_stock_available < p_quantity THEN
        RAISE insufficient_stock;
    END IF;
    
    -- Create new order
    p_order_id := order_seq.NEXTVAL;
    
    INSERT INTO orders (order_id, customer_id, shipping_address, payment_method, status_id)
    VALUES (p_order_id, p_customer_id, p_shipping_address, p_payment_method, 1);
    
    -- Add order item (triggers will handle stock update and total calculation)
    INSERT INTO order_items (order_item_id, order_id, book_id, quantity, unit_price)
    VALUES (order_item_seq.NEXTVAL, p_order_id, p_book_id, p_quantity, v_book_price);
    
    COMMIT;
    
    DBMS_OUTPUT.PUT_LINE('Order #' || p_order_id || ' placed successfully for customer #' || p_customer_id);
    
EXCEPTION
    WHEN customer_not_found THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20004, 'Customer ID ' || p_customer_id || ' not found or inactive');
    WHEN book_not_found THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20005, 'Book ID ' || p_book_id || ' not found or inactive');
    WHEN insufficient_stock THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20006, 'Insufficient stock. Available: ' || v_stock_available || ', Requested: ' || p_quantity);
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20007, 'Error placing order: ' || SQLERRM);
END place_order;
/

-- Procedure 2: Update book stock with validation and logging
CREATE OR REPLACE PROCEDURE update_book_stock (
    p_book_id IN NUMBER,
    p_new_quantity IN NUMBER,
    p_reason IN VARCHAR2 DEFAULT 'Manual stock adjustment'
) IS
    v_old_quantity books.stock_quantity%TYPE;
    v_book_exists NUMBER;
    v_quantity_change NUMBER;
    
    -- Custom exceptions
    book_not_found EXCEPTION;
    invalid_quantity EXCEPTION;
    
    -- Cursor for book validation
    CURSOR c_book_info IS
        SELECT stock_quantity, title
        FROM books 
        WHERE book_id = p_book_id AND is_active = 'Y';
        
    v_book_rec c_book_info%ROWTYPE;
    
BEGIN
    -- Validate input
    IF p_new_quantity < 0 THEN
        RAISE invalid_quantity;
    END IF;
    
    -- Check if book exists using cursor
    OPEN c_book_info;
    FETCH c_book_info INTO v_book_rec;
    
    IF c_book_info%NOTFOUND THEN
        CLOSE c_book_info;
        RAISE book_not_found;
    END IF;
    
    v_old_quantity := v_book_rec.stock_quantity;
    CLOSE c_book_info;
    
    -- Calculate change
    v_quantity_change := p_new_quantity - v_old_quantity;
    
    -- Update stock
    UPDATE books 
    SET stock_quantity = p_new_quantity
    WHERE book_id = p_book_id;
    
    -- Log the change
    INSERT INTO inventory_audit (audit_id, book_id, old_quantity, new_quantity, 
                                quantity_change, change_reason)
    VALUES (audit_seq.NEXTVAL, p_book_id, v_old_quantity, p_new_quantity, 
            v_quantity_change, p_reason);
    
    COMMIT;
    
    DBMS_OUTPUT.PUT_LINE('Stock updated for Book ID ' || p_book_id || 
                        ': ' || v_old_quantity || ' -> ' || p_new_quantity);
    
EXCEPTION
    WHEN book_not_found THEN
        RAISE_APPLICATION_ERROR(-20008, 'Book ID ' || p_book_id || ' not found or inactive');
    WHEN invalid_quantity THEN
        RAISE_APPLICATION_ERROR(-20009, 'Stock quantity cannot be negative');
    WHEN OTHERS THEN
        ROLLBACK;
        RAISE_APPLICATION_ERROR(-20010, 'Error updating stock: ' || SQLERRM);
END update_book_stock;
/

-- ===============================================
-- 10. CREATE FUNCTIONS
-- ===============================================

-- Function 1: Calculate customer's total spending
CREATE OR REPLACE FUNCTION calculate_customer_total_spent (
    p_customer_id IN NUMBER
) RETURN NUMBER IS
    v_total_spent NUMBER := 0;
    v_customer_exists NUMBER;
    
    -- Exception
    customer_not_found EXCEPTION;
BEGIN
    -- Validate customer exists
    SELECT COUNT(*) INTO v_customer_exists 
    FROM customers WHERE customer_id = p_customer_id;
    
    IF v_customer_exists = 0 THEN
        RAISE customer_not_found;
    END IF;
    
    -- Calculate total spent (exclude cancelled orders)
    SELECT NVL(SUM(total_amount), 0) 
    INTO v_total_spent
    FROM orders 
    WHERE customer_id = p_customer_id 
    AND status_id != 5; -- Not cancelled
    
    RETURN v_total_spent;
    
EXCEPTION
    WHEN customer_not_found THEN
        RAISE_APPLICATION_ERROR(-20011, 'Customer ID ' || p_customer_id || ' not found');
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20012, 'Error calculating total spent: ' || SQLERRM);
END calculate_customer_total_spent;
/

-- Function 2: Get book's average rating
CREATE OR REPLACE FUNCTION get_book_average_rating (
    p_book_id IN NUMBER
) RETURN NUMBER IS
    v_avg_rating NUMBER := 0;
    v_book_exists NUMBER;
    
    -- Exception
    book_not_found EXCEPTION;
BEGIN
    -- Validate book exists
    SELECT COUNT(*) INTO v_book_exists 
    FROM books WHERE book_id = p_book_id;
    
    IF v_book_exists = 0 THEN
        RAISE book_not_found;
    END IF;
    
    -- Get average rating
    SELECT NVL(AVG(rating), 0) 
    INTO v_avg_rating
    FROM reviews 
    WHERE book_id = p_book_id;
    
    RETURN ROUND(v_avg_rating, 2);
    
EXCEPTION
    WHEN book_not_found THEN
        RAISE_APPLICATION_ERROR(-20013, 'Book ID ' || p_book_id || ' not found');
    WHEN OTHERS THEN
        RAISE_APPLICATION_ERROR(-20014, 'Error getting book rating: ' || SQLERRM);
END get_book_average_rating;
/

-- ===============================================
-- 11. CREATE PACKAGE
-- ===============================================

-- Package Specification
CREATE OR REPLACE PACKAGE bookstore_manager IS
    -- Global constants
    g_tax_rate CONSTANT NUMBER := 0.13;
    g_shipping_cost CONSTANT NUMBER := 9.99;
    g_free_shipping_threshold CONSTANT NUMBER := 50.00;
    
    -- Global variables using %TYPE
    g_last_order_id orders.order_id%TYPE;
    g_last_customer_id customers.customer_id%TYPE;
    
    -- Public procedures (reusing the ones created above)
    PROCEDURE place_order (
        p_customer_id IN NUMBER,
        p_book_id IN NUMBER,
        p_quantity IN NUMBER,
        p_shipping_address IN VARCHAR2 DEFAULT NULL,
        p_payment_method IN VARCHAR2 DEFAULT 'CREDIT_CARD',
        p_order_id OUT NUMBER
    );
    
    PROCEDURE update_book_stock (
        p_book_id IN NUMBER,
        p_new_quantity IN NUMBER,
        p_reason IN VARCHAR2 DEFAULT 'Manual stock adjustment'
    );
    
    -- Public functions (reusing the ones created above)
    FUNCTION calculate_customer_total_spent (
        p_customer_id IN NUMBER
    ) RETURN NUMBER;
    
    FUNCTION get_book_average_rating (
        p_book_id IN NUMBER
    ) RETURN NUMBER;
    
    -- Additional package-specific functions
    FUNCTION calculate_shipping_cost (
        p_subtotal IN NUMBER
    ) RETURN NUMBER;
    
    FUNCTION get_customer_order_count (
        p_customer_id IN NUMBER
    ) RETURN NUMBER;
    
    -- Procedure to get order summary using %ROWTYPE
    PROCEDURE get_order_summary (
        p_order_id IN NUMBER,
        p_order_info OUT orders%ROWTYPE
    );
    
END bookstore_manager;
/

-- Package Body
CREATE OR REPLACE PACKAGE BODY bookstore_manager IS
    
    -- Private variables
    v_debug_mode BOOLEAN := TRUE;
    
    -- Private procedure for logging
    PROCEDURE log_debug (p_message IN VARCHAR2) IS
    BEGIN
        IF v_debug_mode THEN
            DBMS_OUTPUT.PUT_LINE('[DEBUG] ' || TO_CHAR(SYSDATE, 'HH24:MI:SS') || ' - ' || p_message);
        END IF;
    END log_debug;
    
    -- Implementation of place_order procedure
    PROCEDURE place_order (
        p_customer_id IN NUMBER,
        p_book_id IN NUMBER,
        p_quantity IN NUMBER,
        p_shipping_address IN VARCHAR2 DEFAULT NULL,
        p_payment_method IN VARCHAR2 DEFAULT 'CREDIT_CARD',
        p_order_id OUT NUMBER
    ) IS
        v_book_price books.price%TYPE;
        v_stock_available books.stock_quantity%TYPE;
        v_customer_exists NUMBER;
        
        -- Exception declarations
        insufficient_stock EXCEPTION;
        customer_not_found EXCEPTION;
        book_not_found EXCEPTION;
        
    BEGIN
        log_debug('Starting order placement for customer: ' || p_customer_id);
        
        -- Validate customer exists
        SELECT COUNT(*) INTO v_customer_exists 
        FROM customers WHERE customer_id = p_customer_id AND is_active = 'Y';
        
        IF v_customer_exists = 0 THEN
            RAISE customer_not_found;
        END IF;
        
        -- Check if book exists and get details
        BEGIN
            SELECT price, stock_quantity 
            INTO v_book_price, v_stock_available
            FROM books 
            WHERE book_id = p_book_id AND is_active = 'Y';
        EXCEPTION
            WHEN NO_DATA_FOUND THEN
                RAISE book_not_found;
        END;
        
        -- Check stock availability
        IF v_stock_available < p_quantity THEN
            RAISE insufficient_stock;
        END IF;
        
        -- Create new order
        p_order_id := order_seq.NEXTVAL;
        g_last_order_id := p_order_id;
        g_last_customer_id := p_customer_id;
        
        INSERT INTO orders (order_id, customer_id, shipping_address, payment_method, status_id)
        VALUES (p_order_id, p_customer_id, p_shipping_address, p_payment_method, 1);
        
        -- Add order item
        INSERT INTO order_items (order_item_id, order_id, book_id, quantity, unit_price)
        VALUES (order_item_seq.NEXTVAL, p_order_id, p_book_id, p_quantity, v_book_price);
        
        COMMIT;
        
        log_debug('Order #' || p_order_id || ' placed successfully');
        
    EXCEPTION
        WHEN customer_not_found THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20004, 'Customer ID ' || p_customer_id || ' not found or inactive');
        WHEN book_not_found THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20005, 'Book ID ' || p_book_id || ' not found or inactive');
        WHEN insufficient_stock THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20006, 'Insufficient stock. Available: ' || v_stock_available || ', Requested: ' || p_quantity);
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20007, 'Error placing order: ' || SQLERRM);
    END place_order;
    
    -- Implementation of update_book_stock procedure
    PROCEDURE update_book_stock (
        p_book_id IN NUMBER,
        p_new_quantity IN NUMBER,
        p_reason IN VARCHAR2 DEFAULT 'Manual stock adjustment'
    ) IS
        v_old_quantity books.stock_quantity%TYPE;
        v_book_exists NUMBER;
        v_quantity_change NUMBER;
        
        -- Custom exceptions
        book_not_found EXCEPTION;
        invalid_quantity EXCEPTION;
        
        -- Cursor for book validation
        CURSOR c_book_info IS
            SELECT stock_quantity, title
            FROM books 
            WHERE book_id = p_book_id AND is_active = 'Y';
            
        v_book_rec c_book_info%ROWTYPE;
        
    BEGIN
        log_debug('Updating stock for book ID: ' || p_book_id);
        
        -- Validate input
        IF p_new_quantity < 0 THEN
            RAISE invalid_quantity;
        END IF;
        
        -- Check if book exists using cursor
        OPEN c_book_info;
        FETCH c_book_info INTO v_book_rec;
        
        IF c_book_info%NOTFOUND THEN
            CLOSE c_book_info;
            RAISE book_not_found;
        END IF;
        
        v_old_quantity := v_book_rec.stock_quantity;
        CLOSE c_book_info;
        
        -- Calculate change
        v_quantity_change := p_new_quantity - v_old_quantity;
        
        -- Update stock
        UPDATE books 
        SET stock_quantity = p_new_quantity
        WHERE book_id = p_book_id;
        
        -- Log the change
        INSERT INTO inventory_audit (audit_id, book_id, old_quantity, new_quantity, 
                                    quantity_change, change_reason)
        VALUES (audit_seq.NEXTVAL, p_book_id, v_old_quantity, p_new_quantity, 
                v_quantity_change, p_reason);
        
        COMMIT;
        
        log_debug('Stock updated: ' || v_old_quantity || ' -> ' || p_new_quantity);
        
    EXCEPTION
        WHEN book_not_found THEN
            RAISE_APPLICATION_ERROR(-20008, 'Book ID ' || p_book_id || ' not found or inactive');
        WHEN invalid_quantity THEN
            RAISE_APPLICATION_ERROR(-20009, 'Stock quantity cannot be negative');
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE_APPLICATION_ERROR(-20010, 'Error updating stock: ' || SQLERRM);
    END update_book_stock;
    
    -- Implementation of calculate_customer_total_spent function
    FUNCTION calculate_customer_total_spent (
        p_customer_id IN NUMBER
    ) RETURN NUMBER IS
        v_total_spent NUMBER := 0;
        v_customer_exists NUMBER;
        
        -- Exception
        customer_not_found EXCEPTION;
    BEGIN
        -- Validate customer exists
        SELECT COUNT(*) INTO v_customer_exists 
        FROM customers WHERE customer_id = p_customer_id;
        
        IF v_customer_exists = 0 THEN
            RAISE customer_not_found;
        END IF;
        
        -- Calculate total spent (exclude cancelled orders)
        SELECT NVL(SUM(total_amount), 0) 
        INTO v_total_spent
        FROM orders 
        WHERE customer_id = p_customer_id 
        AND status_id != 5; -- Not cancelled
        
        RETURN v_total_spent;
        
    EXCEPTION
        WHEN customer_not_found THEN
            RAISE_APPLICATION_ERROR(-20011, 'Customer ID ' || p_customer_id || ' not found');
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20012, 'Error calculating total spent: ' || SQLERRM);
    END calculate_customer_total_spent;
    
    -- Implementation of get_book_average_rating function
    FUNCTION get_book_average_rating (
        p_book_id IN NUMBER
    ) RETURN NUMBER IS
        v_avg_rating NUMBER := 0;
        v_book_exists NUMBER;
        
        -- Exception
        book_not_found EXCEPTION;
    BEGIN
        -- Validate book exists
        SELECT COUNT(*) INTO v_book_exists 
        FROM books WHERE book_id = p_book_id;
        
        IF v_book_exists = 0 THEN
            RAISE book_not_found;
        END IF;
        
        -- Get average rating
        SELECT NVL(AVG(rating), 0) 
        INTO v_avg_rating
        FROM reviews 
        WHERE book_id = p_book_id;
        
        RETURN ROUND(v_avg_rating, 2);
        
    EXCEPTION
        WHEN book_not_found THEN
            RAISE_APPLICATION_ERROR(-20013, 'Book ID ' || p_book_id || ' not found');
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20014, 'Error getting book rating: ' || SQLERRM);
    END get_book_average_rating;
    
    -- Implementation of calculate_shipping_cost function
    FUNCTION calculate_shipping_cost (
        p_subtotal IN NUMBER
    ) RETURN NUMBER IS
    BEGIN
        IF p_subtotal >= g_free_shipping_threshold THEN
            RETURN 0;
        ELSE
            RETURN g_shipping_cost;
        END IF;
    END calculate_shipping_cost;
    
    -- Implementation of get_customer_order_count function
    FUNCTION get_customer_order_count (
        p_customer_id IN NUMBER
    ) RETURN NUMBER IS
        v_order_count NUMBER := 0;
    BEGIN
        SELECT COUNT(*)
        INTO v_order_count
        FROM orders
        WHERE customer_id = p_customer_id
        AND status_id != 5; -- Not cancelled
        
        RETURN v_order_count;
        
    EXCEPTION
        WHEN OTHERS THEN
            RETURN 0;
    END get_customer_order_count;
    
    -- Implementation of get_order_summary procedure using %ROWTYPE
    PROCEDURE get_order_summary (
        p_order_id IN NUMBER,
        p_order_info OUT orders%ROWTYPE
    ) IS
        order_not_found EXCEPTION;
    BEGIN
        SELECT *
        INTO p_order_info
        FROM orders
        WHERE order_id = p_order_id;
        
    EXCEPTION
        WHEN NO_DATA_FOUND THEN
            RAISE_APPLICATION_ERROR(-20015, 'Order ID ' || p_order_id || ' not found');
        WHEN OTHERS THEN
            RAISE_APPLICATION_ERROR(-20016, 'Error retrieving order summary: ' || SQLERRM);
    END get_order_summary;
    
END bookstore_manager;
/

-- ===============================================
-- 12. TEST SCRIPTS
-- ===============================================

-- Test Script 1: Test basic functionality
SET SERVEROUTPUT ON;

BEGIN
    DBMS_OUTPUT.PUT_LINE('=== TESTING BOOKSTORE DATABASE ===');
    DBMS_OUTPUT.PUT_LINE('');
    
    -- Test placing an order using the package
    DECLARE
        v_order_id NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('1. Testing order placement...');
        bookstore_manager.place_order(
            p_customer_id => 1001,
            p_book_id => 2001,
            p_quantity => 2,
            p_shipping_address => '123 Test Street, Toronto, ON',
            p_order_id => v_order_id
        );
        DBMS_OUTPUT.PUT_LINE('   Order placed successfully. Order ID: ' || v_order_id);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
    
    DBMS_OUTPUT.PUT_LINE('');
    
    -- Test customer total spent calculation
    DECLARE
        v_total NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('2. Testing customer total spent calculation...');
        v_total := bookstore_manager.calculate_customer_total_spent(1001);
        DBMS_OUTPUT.PUT_LINE('   Customer 1001 total spent:'  || TO_CHAR(v_total, '999.99'));
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
    
    DBMS_OUTPUT.PUT_LINE('');
    
    -- Test book rating function
    DECLARE
        v_rating NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('3. Testing book average rating...');
        v_rating := bookstore_manager.get_book_average_rating(2001);
        DBMS_OUTPUT.PUT_LINE('   Book 2001 average rating: ' || v_rating);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
    
    DBMS_OUTPUT.PUT_LINE('');
    
    -- Test stock update
    BEGIN
        DBMS_OUTPUT.PUT_LINE('4. Testing stock update...');
        bookstore_manager.update_book_stock(
            p_book_id => 2002,
            p_new_quantity => 100,
            p_reason => 'New inventory received'
        );
        DBMS_OUTPUT.PUT_LINE('   Stock updated successfully');
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
    
    DBMS_OUTPUT.PUT_LINE('');
    
    -- Test shipping cost calculation
    DECLARE
        v_shipping_cost NUMBER;
    BEGIN
        DBMS_OUTPUT.PUT_LINE('5. Testing shipping cost calculation...');
        v_shipping_cost := bookstore_manager.calculate_shipping_cost(25.00);
        DBMS_OUTPUT.PUT_LINE('   Shipping for $25 order:'  || v_shipping_cost);
        
        v_shipping_cost := bookstore_manager.calculate_shipping_cost(75.00);
        DBMS_OUTPUT.PUT_LINE('   Shipping for $75 order:'  || v_shipping_cost);
    EXCEPTION
        WHEN OTHERS THEN
            DBMS_OUTPUT.PUT_LINE('   Error: ' || SQLERRM);
    END;
    
END;
/

-- Test Script 2: Insert sample reviews to test rating trigger
INSERT INTO reviews (review_id, book_id, customer_id, rating, review_title, review_text)
VALUES (review_seq.NEXTVAL, 2001, 1001, 5, 'Excellent Book!', 'Really enjoyed reading this book. Highly recommended!');

INSERT INTO reviews (review_id, book_id, customer_id, rating, review_title, review_text)
VALUES (review_seq.NEXTVAL, 2001, 1002, 4, 'Good Read', 'Nice story, well written.');

INSERT INTO reviews (review_id, book_id, customer_id, rating, review_title, review_text)
VALUES (review_seq.NEXTVAL, 2002, 1003, 5, 'Must Read for Developers', 'Great technical content and examples.');

COMMIT;

-- Test Script 3: Query to verify data and relationships
SELECT 'CUSTOMERS' as table_name, COUNT(*) as record_count FROM customers
UNION ALL
SELECT 'BOOKS', COUNT(*) FROM books
UNION ALL
SELECT 'ORDERS', COUNT(*) FROM orders
UNION ALL
SELECT 'ORDER_ITEMS', COUNT(*) FROM order_items
UNION ALL
SELECT 'REVIEWS', COUNT(*) FROM reviews
UNION ALL
SELECT 'CATEGORIES', COUNT(*) FROM categories
UNION ALL
SELECT 'INVENTORY_AUDIT', COUNT(*) FROM inventory_audit;

-- Display book ratings after reviews
SELECT b.title, b.average_rating, b.total_reviews, b.stock_quantity
FROM books b
WHERE b.total_reviews > 0;

-- Final completion message
BEGIN
    DBMS_OUTPUT.PUT_LINE('=== DATABASE SETUP COMPLETE ===');
END;
