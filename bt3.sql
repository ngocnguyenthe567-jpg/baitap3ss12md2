

CREATE TABLE order_logs (
    log_id INT PRIMARY KEY AUTO_INCREMENT,
    order_id INT NOT NULL,
    old_status ENUM('Pending', 'Completed', 'Cancelled'),
    new_status ENUM('Pending', 'Completed', 'Cancelled'),
    log_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    FOREIGN KEY (order_id) REFERENCES orders(order_id) ON DELETE CASCADE
);


DELIMITER //

CREATE TRIGGER before_insert_check_payment
BEFORE INSERT ON payments
FOR EACH ROW
BEGIN
    DECLARE v_total_amount DECIMAL(10, 2);
    
    SELECT total_amount INTO v_total_amount
    FROM orders
    WHERE order_id = NEW.order_id;
    
    IF NEW.amount != v_total_amount THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'Lỗi: Số tiền thanh toán không khớp với tổng tiền của đơn hàng!';
    END IF;
END //

CREATE TRIGGER after_update_order_status
AFTER UPDATE ON orders
FOR EACH ROW
BEGIN
    IF OLD.status != NEW.status THEN
        INSERT INTO order_logs (order_id, old_status, new_status)
        VALUES (NOT NULL, OLD.order_id, OLD.status, NEW.status);
    END IF;
END //

DELIMITER ;

DELIMITER //

CREATE PROCEDURE sp_update_order_status_with_payment(
    IN p_order_id INT,
    IN p_new_status ENUM('Pending', 'Completed', 'Cancelled'),
    IN p_payment_amount DECIMAL(10, 2),
    IN p_payment_method VARCHAR(50)
)
BEGIN
    DECLARE v_current_status ENUM('Pending', 'Completed', 'Cancelled');
    
    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' 
        SET MESSAGE_TEXT = 'Giao dịch thất bại: Hệ thống đã tự động ROLLBACK toàn bộ dữ liệu!';
    END;

    START TRANSACTION;

    SELECT status INTO v_current_status
    FROM orders
    WHERE order_id = p_order_id;

    IF v_current_status IS NULL THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Đơn hàng không tồn tại!';
    ELIF v_current_status = p_new_status THEN
        ROLLBACK;
        SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Lỗi: Trạng thái mới trùng với trạng thái hiện tại của đơn hàng!';
    END IF;

    IF p_new_status = 'Completed' THEN
        INSERT INTO payments (order_id, payment_date, amount, payment_method, payment_status)
        VALUES (p_order_id, NOW(), p_payment_amount, p_payment_method, 'Completed');
    END IF;

    UPDATE orders
    SET status = p_new_status
    WHERE order_id = p_order_id;

    COMMIT;
END //

DELIMITER ;

