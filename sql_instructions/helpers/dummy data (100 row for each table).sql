/*
الاعتماد هنا على CONNECT BY LEVEL <= 100 مع إزاحة المعرّفات (10000+) يضمن عدم التصادم مع الصفوف الأولية، ويحافظ على سلامة المفاتيح الأجنبية وأنواع المعاملات (WITHDRAWAL, TRANSFER, DEPOSIT).
*/

-- 1. BRANCH (100 سطر)
INSERT INTO branch (branch_id, branch_code, address, phone)
SELECT
    10000 + LEVEL,
    'BR-DUMMY-' || LPAD(LEVEL, 3, '0'),
    'City-' || MOD(LEVEL, 10) || ' Street ' || LEVEL,
    '+963-11-' || LPAD(7000000 + LEVEL, 7, '0')
FROM dual
CONNECT BY LEVEL <= 100;

-- 2. EMPLOYEE (100 سطر)
INSERT INTO employee (employee_id, first_name, last_name, position, branch_id)
SELECT
    10000 + LEVEL,
    'EmpFirst' || LEVEL,
    'EmpLast' || LEVEL,
    CASE MOD(LEVEL, 4)
        WHEN 0 THEN 'Manager'
        WHEN 1 THEN 'Teller'
        WHEN 2 THEN 'Loan Officer'
        ELSE 'Auditor'
    END,
    10000 + MOD(LEVEL - 1, 100) + 1
FROM dual
CONNECT BY LEVEL <= 100;

-- 3. CUSTOMER (100 سطر)
INSERT INTO customer (customer_id, first_name, last_name, date_of_birth, address, phone, email)
SELECT
    10000 + LEVEL,
    'CustFirst' || LEVEL,
    'CustLast' || LEVEL,
    ADD_MONTHS(DATE '1970-01-01', MOD(LEVEL * 37, 360)),
    'District ' || MOD(LEVEL, 15) || ', Bldg ' || LEVEL,
    '+963-9' || LPAD(10000000 + LEVEL, 8, '0'),
    'customer' || LEVEL || '@banktest.local'
FROM dual
CONNECT BY LEVEL <= 100;

-- 4. ACCOUNT (100 سطر)
INSERT INTO account (account_id, account_number, account_type, balance, opening_date, branch_id)
SELECT
    10000 + LEVEL,
    'ACC-DM-' || LPAD(10000 + LEVEL, 6, '0'),
    CASE MOD(LEVEL, 3)
        WHEN 0 THEN 'SAVINGS'
        WHEN 1 THEN 'CHECKING'
        ELSE 'DEPOSIT'
    END,
    ROUND(500 + MOD(LEVEL * 317, 25000) + 0.25, 2),
    DATE '2023-01-01' + MOD(LEVEL * 7, 700),
    10000 + MOD(LEVEL - 1, 100) + 1
FROM dual
CONNECT BY LEVEL <= 100;

-- 5. CUSTOMER_ACCOUNT (100 زوج فريد لتفادي تكرار المفتاح المركب)
INSERT INTO customer_account (customer_id, account_id, ownership_share)
SELECT
    10000 + LEVEL,
    10000 + LEVEL,
    100.00
FROM dual
CONNECT BY LEVEL <= 100;

-- 6. CARD (100 سطر)
INSERT INTO card (card_id, card_number, card_type, expiration_date, cvv_code, issue_date, card_status, account_id, customer_id)
SELECT
    10000 + LEVEL,
    '4916' || LPAD(100000000000 + LEVEL, 12, '0'),
    CASE MOD(LEVEL, 2) WHEN 0 THEN 'DEBIT' ELSE 'CREDIT' END,
    ADD_MONTHS(DATE '2027-01-01', MOD(LEVEL, 36)),
    LPAD(MOD(LEVEL * 73, 899) + 100, 3, '0'),
    DATE '2024-01-01' + MOD(LEVEL * 5, 500),
    CASE MOD(LEVEL, 4) WHEN 0 THEN 'BLOCKED' ELSE 'ACTIVE' END,
    10000 + LEVEL,
    10000 + LEVEL
FROM dual
CONNECT BY LEVEL <= 100;

-- 7. LOAN (100 سطر)
INSERT INTO loan (loan_id, loan_amount, interest_rate, term, application_date, approval_status, customer_id)
SELECT
    10000 + LEVEL,
    ROUND(2000 + MOD(LEVEL * 550, 45000), 2),
    ROUND(3.5 + MOD(LEVEL, 9) * 0.75, 2),
    12 * (MOD(LEVEL, 5) + 1),
    DATE '2024-06-01' + MOD(LEVEL * 4, 400),
    CASE MOD(LEVEL, 3)
        WHEN 0 THEN 'APPROVED'
        WHEN 1 THEN 'PENDING'
        ELSE 'REJECTED'
    END,
    10000 + LEVEL
FROM dual
CONNECT BY LEVEL <= 100;

-- 8. LOAN_PAYMENT (100 سطر)
INSERT INTO loan_payment (
    payment_id, loan_id, customer_id, account_id,
    payment_date, payment_amount, remaining_balance,
    payment_status, late_fee, account_cut_off_date
)
SELECT
    10000 + LEVEL,
    10000 + LEVEL,
    10000 + LEVEL,
    10000 + LEVEL,
    DATE '2025-01-10' + MOD(LEVEL * 3, 300),
    ROUND(250 + MOD(LEVEL * 95, 1500), 2),
    ROUND(1000 + MOD(LEVEL * 410, 20000), 2),
    CASE MOD(LEVEL, 3)
        WHEN 0 THEN 'PAID'
        WHEN 1 THEN 'PARTIAL'
        ELSE 'LATE'
    END,
    CASE WHEN MOD(LEVEL, 3) = 2 THEN ROUND(15 + MOD(LEVEL * 7, 80), 2) ELSE NULL END,
    DATE '2025-01-05' + MOD(LEVEL * 3, 300)
FROM dual
CONNECT BY LEVEL <= 100;

-- 9. EXTERNAL_CUSTOMER (100 سطر)
INSERT INTO external_customer (ecustomer_id, first_name, last_name, bank_name, iban_number, account_number)
SELECT
    10000 + LEVEL,
    'ExtFirst' || LEVEL,
    'ExtLast' || LEVEL,
    'External Bank ' || MOD(LEVEL, 8),
    'SY' || LPAD(1000000000000000000000 + LEVEL, 22, '0'),
    'EXT-ACC-' || LPAD(LEVEL, 6, '0')
FROM dual
CONNECT BY LEVEL <= 100;

-- 10. TRANSACTION (100 سطر)
INSERT INTO transaction (
    transaction_id, transaction_date, transaction_type, amount, description,
    sender_account_id, receiver_account_id, ecustomer_id, card_id, employee_id
)
SELECT
    10000 + LEVEL,
    DATE '2026-01-01' + MOD(LEVEL * 3, 340),
    CASE MOD(LEVEL, 3)
        WHEN 0 THEN 'DEPOSIT'
        WHEN 1 THEN 'WITHDRAWAL'
        ELSE 'TRANSFER'
    END,
    ROUND(50 + MOD(LEVEL * 137, 5000) + 0.50, 2),
    'Dummy transaction #' || LEVEL,
    10000 + LEVEL,
    CASE WHEN MOD(LEVEL, 3) = 2 THEN 10000 + MOD(LEVEL, 100) + 1 ELSE NULL END,
    CASE WHEN MOD(LEVEL, 5) = 0 THEN 10000 + LEVEL ELSE NULL END,
    CASE WHEN MOD(LEVEL, 2) = 0 THEN 10000 + LEVEL ELSE NULL END,
    CASE WHEN MOD(LEVEL, 4) = 0 THEN NULL ELSE 10000 + LEVEL END
FROM dual
CONNECT BY LEVEL <= 100;

COMMIT;