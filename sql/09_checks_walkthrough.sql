-- Вариант 02. Выполнять по блокам. Блоки 4–14 только на отдельной pm11_check_v02.
-- Основа — проверочные запросы УП ПМ.11, М.14–М.23.

-- 1. До переноса. Сверить число строк и первую координату.
SELECT 'products.csv' AS source, COUNT(*) AS rows_loaded,
 MIN(source_row) AS first_row FROM stg_products
UNION ALL SELECT 'sizes.csv',COUNT(*),MIN(source_row) FROM stg_sizes
UNION ALL SELECT 'stock.csv',COUNT(*),MIN(source_row) FROM stg_stock
UNION ALL SELECT 'users.csv',COUNT(*),MIN(source_row) FROM stg_users
UNION ALL SELECT 'orders.csv',COUNT(*),MIN(source_row) FROM stg_orders;

-- 2. До переноса. Сумма, примеры и поиск потерянных связей.
SELECT SUM(CAST(available AS SIGNED)) AS source_stock_total FROM stg_stock;
SELECT source_file,source_row,name,price FROM stg_products ORDER BY source_row LIMIT 3;
SELECT s.source_file,s.source_row,s.name,s.manufacturer
 FROM stg_stock s LEFT JOIN stg_products p ON p.name=s.name AND p.manufacturer=s.manufacturer
 WHERE p.name IS NULL ORDER BY s.source_row;

-- 3. После приёма в любой БД. Сравнить с checks/control.json.
SELECT (SELECT COUNT(*) FROM product) AS models,
 (SELECT COUNT(*) FROM size) AS sizes,
 (SELECT COUNT(*) FROM stock_item) AS positions,
 (SELECT COUNT(*) FROM customer) AS customers,
 (SELECT COUNT(*) FROM sales_order) AS orders,
 (SELECT COUNT(*) FROM order_line) AS order_lines,
 (SELECT SUM(available) FROM stock_item) AS stock_total,
 (SELECT SUM(quantity*unit_price) FROM order_line) AS history_total,
 (SELECT COUNT(DISTINCT source_file,source_row) FROM import_issue
 WHERE disposition='отклонено') AS rejected_now;

-- 4. Только pm11_check_v02 до 03_import.sql. Записать исходные значения.
SELECT s.source_row,s.name,o.quantity FROM stg_stock s JOIN stg_orders o USING(source_row) WHERE s.source_row=2;

-- 5. Только pm11_check_v02. Внести две ошибки, затем импортировать 03_import.sql (ожидается #1644).
UPDATE stg_stock SET name='Несуществующая модель' WHERE source_row=2;
UPDATE stg_orders SET quantity='0' WHERE source_row=2;

-- 6. До возврата значений экспортировать в checks/rejections-before.csv.
SELECT source_file,source_row,issue_code,reason,disposition,old_value,new_value
 FROM import_issue WHERE disposition='отклонено' ORDER BY source_file,source_row,issue_code;

-- 7. После отказа сумма записей во всех десяти таблицах равна нулю.
SELECT (SELECT COUNT(*) FROM product) AS models, (SELECT COUNT(*) FROM stock_item) AS positions,
 (SELECT COUNT(*) FROM customer) AS customers, (SELECT COUNT(*) FROM sales_order) AS orders,
 (SELECT COUNT(*) FROM order_line) AS order_lines,
 (SELECT COUNT(*) FROM category)+(SELECT COUNT(*) FROM subcategory)
 +(SELECT COUNT(*) FROM manufacturer)+(SELECT COUNT(*) FROM size)
 +(SELECT COUNT(*) FROM app_role) AS reference_rows;

-- 8. Только в проверочной БД после отказа. Вернуть значения и повторить приём.
UPDATE stg_stock SET name='Куртка монтажника' WHERE source_row=2;
UPDATE stg_orders SET quantity='1' WHERE source_row=2;
CALL import_checked();

-- 9. После успешного повтора сверить также блок 3.
SELECT COUNT(*) AS rejected_now, (SELECT COUNT(*) FROM product) AS models,
 (SELECT COUNT(*) FROM stock_item) AS positions, (SELECT COUNT(*) FROM order_line) AS order_lines,
 (SELECT SUM(quantity*unit_price) FROM order_line) AS historical_total
 FROM import_issue WHERE disposition='отклонено';

-- 10. Опыт с прайсом. Целиком за один запуск.
START TRANSACTION;
SET @pid := (SELECT s.product_id FROM stock_item s
 JOIN order_line l USING(item_id) ORDER BY l.order_id,l.item_id LIMIT 1);
SELECT 'before' AS phase,price AS current_price,
 (SELECT SUM(quantity*unit_price) FROM order_line) AS history_total
FROM product WHERE product_id=@pid;
UPDATE product SET price=price+17 WHERE product_id=@pid;
SELECT 'after' AS phase,price AS current_price,
 (SELECT SUM(quantity*unit_price) FROM order_line) AS history_total
FROM product WHERE product_id=@pid;
ROLLBACK;
SELECT 'restored' AS phase,price AS current_price,
 (SELECT SUM(quantity*unit_price) FROM order_line) AS history_total
FROM product WHERE product_id=@pid;

-- 11. Отдельный запуск. Ожидается #1062.
INSERT INTO stock_item(product_id,size_id,available)
SELECT product_id,size_id,available FROM stock_item ORDER BY item_id LIMIT 1;

-- 12. Отдельный запуск. Ожидается #4025.
UPDATE stock_item SET available=-1 ORDER BY item_id LIMIT 1;

-- 13. Отдельный запуск. Ожидается #1452.
INSERT INTO stock_item(product_id,size_id,available)
SELECT MAX(product_id)+1000,(SELECT MIN(size_id) FROM size),0 FROM product;

-- 14. Допустимое изменение. Целиком за один запуск, затем повторить блок 3.
START TRANSACTION;
SELECT item_id,available FROM stock_item ORDER BY item_id LIMIT 1;
UPDATE stock_item SET available=available+1 ORDER BY item_id LIMIT 1;
SELECT item_id,available FROM stock_item ORDER BY item_id LIMIT 1;
ROLLBACK;
SELECT item_id,available FROM stock_item ORDER BY item_id LIMIT 1;
