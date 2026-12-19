-- الفروع
INSERT INTO branch VALUES (1, 'BR-DAM-01', 'Damascus - Mazzeh', '+963-11-6611001');
INSERT INTO branch VALUES (2, 'BR-ALP-02', 'Aleppo - Al-Jamiliyah', '+963-21-2222002');

-- الموظفون
INSERT INTO employee VALUES (101, 'Samer', 'Haddad', 'Teller', 1);
INSERT INTO employee VALUES (102, 'Rania', 'Khoury', 'Loan Officer', 2);

-- العملاء
INSERT INTO customer VALUES (201, 'Ahmad', 'Al-Mansoor', DATE '1992-05-14', 'Damascus', '+963-944-111222', 'ahmad.m@example.com');
INSERT INTO customer VALUES (202, 'Lina', 'Darwish', DATE '1995-09-23', 'Aleppo', '+963-933-333444', 'lina.d@example.com');

-- الحسابات (يتضمن الحساب رقم 1001)
INSERT INTO account VALUES (1001, '1001', 'SAVINGS', 15000.00, DATE '2024-01-10', 1);
INSERT INTO account VALUES (1002, '1002', 'CHECKING', 8500.00, DATE '2024-03-15', 1);
INSERT INTO account VALUES (1003, '1003', 'SAVINGS', 4200.00, DATE '2025-02-01', 2);

-- ربط العملاء بالحسابات
INSERT INTO customer_account VALUES (201, 1001, 100.00);
INSERT INTO customer_account VALUES (201, 1002, 50.00);
INSERT INTO customer_account VALUES (202, 1002, 50.00);
INSERT INTO customer_account VALUES (202, 1003, 100.00);

-- البطاقات
INSERT INTO card VALUES (301, '4532010000001001', 'DEBIT', DATE '2028-12-31', '742', DATE '2024-01-15', 'ACTIVE', 1001, 201);
INSERT INTO card VALUES (302, '5412750000001003', 'CREDIT', DATE '2027-08-31', '918', DATE '2025-02-10', 'ACTIVE', 1003, 202);

-- القروض
INSERT INTO loan VALUES (401, 20000.00, 5.50, 24, DATE '2025-01-20', 'APPROVED', 201);
INSERT INTO loan VALUES (402, 10000.00, 6.00, 12, DATE '2025-04-05', 'APPROVED', 202);

-- دفعات القروض
INSERT INTO loan_payment VALUES (501, 401, 201, 1001, DATE '2025-02-20', 1000.00, 19000.00, 'PAID', NULL, DATE '2025-02-25');
INSERT INTO loan_payment VALUES (502, 402, 202, 1003, DATE '2025-05-05', 900.00, 9100.00, 'PAID', 25.00, DATE '2025-05-01');

-- عميل خارجي
INSERT INTO external_customer VALUES (601, 'Tariq', 'Nassar', 'National Commercial Bank', 'SY2700110000123456789012', '99001122');

-- المعاملات المالية (WITHDRAWAL, TRANSFER, DEPOSIT)
INSERT INTO transaction VALUES (701, DATE '2026-01-10', 'DEPOSIT', 2500.00, 'Salary deposit', 1001, 1001, NULL, NULL, 101);
INSERT INTO transaction VALUES (702, DATE '2026-01-15', 'WITHDRAWAL', 500.00, 'ATM cash withdrawal', 1001, NULL, NULL, 301, NULL);
INSERT INTO transaction VALUES (703, DATE '2026-01-20', 'TRANSFER', 1200.00, 'Internal transfer', 1001, 1002, NULL, NULL, 101);

-- dont forget to commit
COMMIT;


-- التحقق السريع
-- بعد تنفيذ الجداول والبيانات، يمكنك التحقق من عدد الصفوف في كل جدول عبر:

-- to update statistics so row nummbers will not appear as null in the next select query
EXEC DBMS_STATS.GATHER_SCHEMA_STATS(USER);

SELECT table_name, num_rows
FROM user_tables
ORDER BY table_name;