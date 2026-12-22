-- ##################################
-- 2. Effective Databases & PL_SQL
-- ##################################

/*
important note: run this file as the user HOMEWORKU (connection to ORCLPDB1),
AFTER building the tables (section 1.9) and AFTER loading the dummy data
(helpers folder). Loading the data first matters: the triggers below would
otherwise fire on the dummy inserts and change balances.
Every PL/SQL object ends with a "/" on its own line, and each test block is
written so that the expected errors are printed instead of stopping the script.
If an object says "compiled with errors" run:  SHOW ERRORS
*/

--to see error messages
SET SERVEROUTPUT ON

------------------------------------------------------------------------
-- 2.0 extra privileges for homeworku (run this ONE statement as SYS,
--     connection to ORCLPDB1; homeworku itself cannot grant it to itself)
------------------------------------------------------------------------
GRANT CREATE TRIGGER, CREATE PROCEDURE, CREATE SEQUENCE TO homeworku;

------------------------------------------------------------------------
-- 2.1 prevent modifying or deleting any financial transaction
--     after it was recorded (accounting integrity)
------------------------------------------------------------------------
-- a wrong transaction is corrected by inserting a new opposite one
CREATE OR REPLACE TRIGGER trg_transaction_immutable
BEFORE UPDATE OR DELETE ON transaction
BEGIN
  RAISE_APPLICATION_ERROR(-20001,
    'Financial transactions cannot be modified or deleted after they are recorded.');
END;
/

-- tests (both must fail with ORA-20001)
BEGIN
  UPDATE transaction SET amount = 1 WHERE transaction_id = 701;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error (update): ' || SQLERRM);
END;
/

BEGIN
  DELETE FROM transaction WHERE transaction_id = 701;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error (delete): ' || SQLERRM);
END;
/

------------------------------------------------------------------------
-- helper function: remaining balance of a loan
-- = remaining_balance of its latest payment, or the full loan amount
--   if no payment was made yet 
------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION fn_loan_remaining (p_loan_id IN NUMBER)
RETURN NUMBER
IS
  v_remaining NUMBER;
BEGIN
  SELECT remaining_balance
    INTO v_remaining
    FROM (SELECT remaining_balance
            FROM loan_payment
           WHERE loan_id = p_loan_id
           ORDER BY payment_date DESC, payment_id DESC)
   WHERE ROWNUM = 1;
  RETURN v_remaining;
EXCEPTION
  WHEN NO_DATA_FOUND THEN
    SELECT loan_amount INTO v_remaining FROM loan WHERE loan_id = p_loan_id;
    RETURN v_remaining;
END;
/

-- test: remaining balance of loan 401 
SELECT fn_loan_remaining(401) AS remaining_loan_401 FROM dual;

------------------------------------------------------------------------
-- 2.2 prevent deleting an account if its owner still has an unpaid loan
--     or the account still has a positive balance
------------------------------------------------------------------------
-- "unpaid loan" = an APPROVED loan of any owner of the account whose
-- remaining balance is greater than zero
CREATE OR REPLACE TRIGGER trg_account_no_delete
BEFORE DELETE ON account
FOR EACH ROW
DECLARE
  v_unpaid_loans NUMBER;
BEGIN
  IF :OLD.balance > 0 THEN
    RAISE_APPLICATION_ERROR(-20010,
      'Account ' || :OLD.account_id || ' cannot be deleted: it still has a positive balance.');
  END IF;

  SELECT COUNT(*)
    INTO v_unpaid_loans
    FROM loan l
   WHERE l.approval_status = 'APPROVED'
     AND fn_loan_remaining(l.loan_id) > 0
     AND l.customer_id IN (SELECT ca.customer_id
                             FROM customer_account ca
                            WHERE ca.account_id = :OLD.account_id);

  IF v_unpaid_loans > 0 THEN
    RAISE_APPLICATION_ERROR(-20011,
      'Account ' || :OLD.account_id || ' cannot be deleted: its owner still has unpaid loans.');
  END IF;
END;
/

-- tests
-- 1) account 1001 has a positive balance -> ORA-20010
BEGIN
  DELETE FROM account WHERE account_id = 1001;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error (balance): ' || SQLERRM);
END;
/

-- 2) an empty account owned by customer 201, who still owes loan 401 -> ORA-20011
INSERT INTO account (account_id, account_number, account_type, balance, opening_date, branch_id)
VALUES (1004, '1004', 'CHECKING', 0, SYSDATE, 1);
INSERT INTO customer_account (customer_id, account_id, ownership_share)
VALUES (201, 1004, 100);

BEGIN
  DELETE FROM customer_account WHERE account_id = 1004;
  DELETE FROM account WHERE account_id = 1004;
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error (unpaid loan): ' || SQLERRM);
END;
/
ROLLBACK;
-- (the rollback also removes the test account 1004)

------------------------------------------------------------------------
-- 2.3 executing a financial transaction: check the balance before
--     WITHDRAWAL / TRANSFER and update the balances of the sender and
--     the receiver according to the transaction type
------------------------------------------------------------------------
-- DEPOSIT    : credit receiver_account_id (or sender_account_id if no receiver)
-- WITHDRAWAL : debit sender_account_id
-- TRANSFER   : debit sender and credit receiver. If the receiver is an external
--              customer (receiver_account_id is NULL, ecustomer_id is set)
--              only the sender is debited
CREATE OR REPLACE TRIGGER trg_transaction_execute
BEFORE INSERT ON transaction
FOR EACH ROW
DECLARE
  v_balance NUMBER;
  v_target  NUMBER;
BEGIN
  IF :NEW.amount IS NULL OR :NEW.amount <= 0 THEN
    RAISE_APPLICATION_ERROR(-20020, 'Transaction amount must be greater than zero.');
  END IF;

  IF :NEW.transaction_type = 'DEPOSIT' THEN
    v_target := NVL(:NEW.receiver_account_id, :NEW.sender_account_id);

    UPDATE account
       SET balance = balance + :NEW.amount
     WHERE account_id = v_target;

    IF SQL%ROWCOUNT = 0 THEN
      RAISE_APPLICATION_ERROR(-20021, 'Account ' || v_target || ' does not exist.');
    END IF;

  ELSE  -- WITHDRAWAL or TRANSFER
    BEGIN
      SELECT balance
        INTO v_balance
        FROM account
       WHERE account_id = :NEW.sender_account_id
         FOR UPDATE;
    EXCEPTION
      WHEN NO_DATA_FOUND THEN
        RAISE_APPLICATION_ERROR(-20021,
          'Account ' || :NEW.sender_account_id || ' does not exist.');
    END;

    IF v_balance < :NEW.amount THEN
      RAISE_APPLICATION_ERROR(-20022,
        'Insufficient balance in account ' || :NEW.sender_account_id ||
        ' (balance ' || v_balance || ', required ' || :NEW.amount || ').');
    END IF;

    IF :NEW.transaction_type = 'TRANSFER' THEN
      IF :NEW.receiver_account_id IS NULL AND :NEW.ecustomer_id IS NULL THEN
        RAISE_APPLICATION_ERROR(-20023,
          'A transfer needs a receiver account or an external customer.');
      END IF;
      IF :NEW.receiver_account_id = :NEW.sender_account_id THEN
        RAISE_APPLICATION_ERROR(-20024, 'Sender and receiver accounts must be different.');
      END IF;
    END IF;

    UPDATE account
       SET balance = balance - :NEW.amount
     WHERE account_id = :NEW.sender_account_id;

    IF :NEW.transaction_type = 'TRANSFER' AND :NEW.receiver_account_id IS NOT NULL THEN
      UPDATE account
         SET balance = balance + :NEW.amount
       WHERE account_id = :NEW.receiver_account_id;

      IF SQL%ROWCOUNT = 0 THEN
        RAISE_APPLICATION_ERROR(-20021,
          'Account ' || :NEW.receiver_account_id || ' does not exist.');
      END IF;
    END IF;
  END IF;
END;
/

-- tests
-- balances before
SELECT account_id, balance FROM account ORDER BY account_id;

-- deposit 1000 into 1001
INSERT INTO transaction (transaction_id, transaction_date, transaction_type, amount,
                         description, sender_account_id, receiver_account_id,
                         ecustomer_id, card_id, employee_id)
VALUES (801, SYSDATE, 'DEPOSIT', 1000, 'Test deposit', 1001, 1001, NULL, NULL, 101);

-- withdrawal 200 from 1001
INSERT INTO transaction (transaction_id, transaction_date, transaction_type, amount,
                         description, sender_account_id, receiver_account_id,
                         ecustomer_id, card_id, employee_id)
VALUES (802, SYSDATE, 'WITHDRAWAL', 200, 'Test withdrawal', 1001, NULL, NULL, 301, NULL);

-- transfer 300 from 1001 to 1002
INSERT INTO transaction (transaction_id, transaction_date, transaction_type, amount,
                         description, sender_account_id, receiver_account_id,
                         ecustomer_id, card_id, employee_id)
VALUES (803, SYSDATE, 'TRANSFER', 300, 'Test transfer', 1001, 1002, NULL, NULL, 101);
COMMIT;

-- balances after: 1001 = before + 1000 - 200 - 300, 1002 = before + 300
SELECT account_id, balance FROM account ORDER BY account_id;

-- withdrawal bigger than the balance -> ORA-20022
BEGIN
  INSERT INTO transaction (transaction_id, transaction_date, transaction_type, amount,
                           description, sender_account_id, receiver_account_id,
                           ecustomer_id, card_id, employee_id)
  VALUES (804, SYSDATE, 'WITHDRAWAL', 99999999, 'Too much', 1001, NULL, NULL, 301, NULL);
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error: ' || SQLERRM);
END;
/

------------------------------------------------------------------------
-- 2.4 registering a new loan payment: calculate the remaining balance
--     automatically and deduct the installment from the customer's account
------------------------------------------------------------------------

CREATE OR REPLACE TRIGGER trg_loan_payment_process
BEFORE INSERT ON loan_payment
FOR EACH ROW
DECLARE
  v_loan_customer NUMBER;
  v_loan_status   loan.approval_status%TYPE;
  v_owned         NUMBER;
  v_previous      NUMBER;
  v_balance       NUMBER;
  v_total_debit   NUMBER;
BEGIN
  BEGIN
    SELECT customer_id, approval_status
      INTO v_loan_customer, v_loan_status
      FROM loan
     WHERE loan_id = :NEW.loan_id;
  EXCEPTION
    WHEN NO_DATA_FOUND THEN
      RAISE_APPLICATION_ERROR(-20030, 'Loan ' || :NEW.loan_id || ' does not exist.');
  END;

  IF v_loan_status <> 'APPROVED' THEN
    RAISE_APPLICATION_ERROR(-20031, 'Loan ' || :NEW.loan_id || ' is not approved.');
  END IF;

  IF v_loan_customer <> :NEW.customer_id THEN
    RAISE_APPLICATION_ERROR(-20032, 'Loan ' || :NEW.loan_id || ' belongs to another customer.');
  END IF;

  SELECT COUNT(*)
    INTO v_owned
    FROM customer_account
   WHERE customer_id = :NEW.customer_id
     AND account_id  = :NEW.account_id;

  IF v_owned = 0 THEN
    RAISE_APPLICATION_ERROR(-20033,
      'Account ' || :NEW.account_id || ' does not belong to customer ' || :NEW.customer_id || '.');
  END IF;

  v_previous := fn_loan_remaining(:NEW.loan_id);

  IF v_previous <= 0 THEN
    RAISE_APPLICATION_ERROR(-20034, 'Loan ' || :NEW.loan_id || ' is already fully paid.');
  END IF;

  IF :NEW.payment_amount > v_previous THEN
    RAISE_APPLICATION_ERROR(-20035,
      'Payment exceeds the remaining loan balance (' || v_previous || ').');
  END IF;

  -- calculated automatically
  :NEW.remaining_balance := v_previous - :NEW.payment_amount;
  IF :NEW.payment_status IS NULL THEN
    :NEW.payment_status := 'PAID';
  END IF;

  -- deduct the installment (and the late fee) from the customer's account
  v_total_debit := :NEW.payment_amount + NVL(:NEW.late_fee, 0);

  SELECT balance INTO v_balance
    FROM account
   WHERE account_id = :NEW.account_id
     FOR UPDATE;

  IF v_balance < v_total_debit THEN
    RAISE_APPLICATION_ERROR(-20036,
      'Insufficient balance in account ' || :NEW.account_id || ' to pay the installment.');
  END IF;

  UPDATE account
     SET balance = balance - v_total_debit
   WHERE account_id = :NEW.account_id;
END;
/

-- tests
SELECT account_id, balance FROM account WHERE account_id = 1001;

-- pay 1000 of loan 401 from account 1001 (remaining_balance and payment_status left out)
INSERT INTO loan_payment (payment_id, loan_id, customer_id, account_id, payment_date,
                          payment_amount, late_fee, account_cut_off_date)
VALUES (810, 401, 201, 1001, SYSDATE, 1000, NULL, SYSDATE);
COMMIT;

-- remaining_balance = previous remaining - 1000, account 1001 debited by 1000
SELECT payment_id, loan_id, payment_amount, remaining_balance, payment_status
  FROM loan_payment WHERE loan_id = 401 ORDER BY payment_date, payment_id;
SELECT account_id, balance FROM account WHERE account_id = 1001;

-- paying with an account that is not the customer's -> ORA-20033
BEGIN
  INSERT INTO loan_payment (payment_id, loan_id, customer_id, account_id, payment_date,
                            payment_amount)
  VALUES (811, 401, 201, 1003, SYSDATE, 500);
EXCEPTION WHEN OTHERS THEN
  DBMS_OUTPUT.PUT_LINE('Expected error: ' || SQLERRM);
END;
/

------------------------------------------------------------------------
-- 2.5 audit log for all tables and all operations, with the old and
--     new values stored as JSON
------------------------------------------------------------------------
CREATE SEQUENCE seq_audit_log START WITH 1 INCREMENT BY 1 NOCACHE;

CREATE TABLE audit_log (
    log_id          NUMBER PRIMARY KEY,
    table_name      VARCHAR2(30)  NOT NULL,
    operation_type  VARCHAR2(10)  NOT NULL,
    operation_time  TIMESTAMP     DEFAULT SYSTIMESTAMP NOT NULL,
    db_user         VARCHAR2(128) DEFAULT SYS_CONTEXT('USERENV', 'SESSION_USER'),
    os_user         VARCHAR2(128) DEFAULT SYS_CONTEXT('USERENV', 'OS_USER'),
    old_values      CLOB,
    new_values      CLOB,
    CONSTRAINT chk_audit_op  CHECK (operation_type IN ('INSERT', 'UPDATE', 'DELETE')),
    CONSTRAINT chk_audit_old CHECK (old_values IS JSON),
    CONSTRAINT chk_audit_new CHECK (new_values IS JSON)
);

-- 2.5.1 audit trigger for the each table 
CREATE OR REPLACE TRIGGER trg_audit_branch
AFTER INSERT OR UPDATE OR DELETE ON branch
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'branch_id'   VALUE :OLD.branch_id,
             'branch_code' VALUE :OLD.branch_code,
             'address'     VALUE :OLD.address,
             'phone'       VALUE :OLD.phone
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'branch_id'   VALUE :NEW.branch_id,
             'branch_code' VALUE :NEW.branch_code,
             'address'     VALUE :NEW.address,
             'phone'       VALUE :NEW.phone
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'BRANCH', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_employee
AFTER INSERT OR UPDATE OR DELETE ON employee
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'employee_id' VALUE :OLD.employee_id,
             'first_name'  VALUE :OLD.first_name,
             'last_name'   VALUE :OLD.last_name,
             'position'    VALUE :OLD.position,
             'branch_id'   VALUE :OLD.branch_id
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'employee_id' VALUE :NEW.employee_id,
             'first_name'  VALUE :NEW.first_name,
             'last_name'   VALUE :NEW.last_name,
             'position'    VALUE :NEW.position,
             'branch_id'   VALUE :NEW.branch_id
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'EMPLOYEE', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_customer
AFTER INSERT OR UPDATE OR DELETE ON customer
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'customer_id'   VALUE :OLD.customer_id,
             'first_name'    VALUE :OLD.first_name,
             'last_name'     VALUE :OLD.last_name,
             'date_of_birth' VALUE :OLD.date_of_birth,
             'address'       VALUE :OLD.address,
             'phone'         VALUE :OLD.phone,
             'email'         VALUE :OLD.email
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'customer_id'   VALUE :NEW.customer_id,
             'first_name'    VALUE :NEW.first_name,
             'last_name'     VALUE :NEW.last_name,
             'date_of_birth' VALUE :NEW.date_of_birth,
             'address'       VALUE :NEW.address,
             'phone'         VALUE :NEW.phone,
             'email'         VALUE :NEW.email
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'CUSTOMER', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_account
AFTER INSERT OR UPDATE OR DELETE ON account
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'account_id'     VALUE :OLD.account_id,
             'account_number' VALUE :OLD.account_number,
             'account_type'   VALUE :OLD.account_type,
             'balance'        VALUE :OLD.balance,
             'opening_date'   VALUE :OLD.opening_date,
             'branch_id'      VALUE :OLD.branch_id
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'account_id'     VALUE :NEW.account_id,
             'account_number' VALUE :NEW.account_number,
             'account_type'   VALUE :NEW.account_type,
             'balance'        VALUE :NEW.balance,
             'opening_date'   VALUE :NEW.opening_date,
             'branch_id'      VALUE :NEW.branch_id
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'ACCOUNT', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_customer_account
AFTER INSERT OR UPDATE OR DELETE ON customer_account
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'customer_id'     VALUE :OLD.customer_id,
             'account_id'      VALUE :OLD.account_id,
             'ownership_share' VALUE :OLD.ownership_share
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'customer_id'     VALUE :NEW.customer_id,
             'account_id'      VALUE :NEW.account_id,
             'ownership_share' VALUE :NEW.ownership_share
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'CUSTOMER_ACCOUNT', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_card
AFTER INSERT OR UPDATE OR DELETE ON card
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'card_id'         VALUE :OLD.card_id,
             'card_number'     VALUE :OLD.card_number,
             'card_type'       VALUE :OLD.card_type,
             'expiration_date' VALUE :OLD.expiration_date,
             'cvv_code'        VALUE :OLD.cvv_code,
             'issue_date'      VALUE :OLD.issue_date,
             'card_status'     VALUE :OLD.card_status,
             'account_id'      VALUE :OLD.account_id,
             'customer_id'     VALUE :OLD.customer_id
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'card_id'         VALUE :NEW.card_id,
             'card_number'     VALUE :NEW.card_number,
             'card_type'       VALUE :NEW.card_type,
             'expiration_date' VALUE :NEW.expiration_date,
             'cvv_code'        VALUE :NEW.cvv_code,
             'issue_date'      VALUE :NEW.issue_date,
             'card_status'     VALUE :NEW.card_status,
             'account_id'      VALUE :NEW.account_id,
             'customer_id'     VALUE :NEW.customer_id
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'CARD', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_loan
AFTER INSERT OR UPDATE OR DELETE ON loan
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'loan_id'          VALUE :OLD.loan_id,
             'loan_amount'      VALUE :OLD.loan_amount,
             'interest_rate'    VALUE :OLD.interest_rate,
             'term'             VALUE :OLD.term,
             'application_date' VALUE :OLD.application_date,
             'approval_status'  VALUE :OLD.approval_status,
             'customer_id'      VALUE :OLD.customer_id
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'loan_id'          VALUE :NEW.loan_id,
             'loan_amount'      VALUE :NEW.loan_amount,
             'interest_rate'    VALUE :NEW.interest_rate,
             'term'             VALUE :NEW.term,
             'application_date' VALUE :NEW.application_date,
             'approval_status'  VALUE :NEW.approval_status,
             'customer_id'      VALUE :NEW.customer_id
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'LOAN', v_op, v_old, v_new);
END;
/


CREATE OR REPLACE TRIGGER trg_audit_loan_payment
AFTER INSERT OR UPDATE OR DELETE ON loan_payment
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'payment_id'           VALUE :OLD.payment_id,
             'loan_id'              VALUE :OLD.loan_id,
             'customer_id'          VALUE :OLD.customer_id,
             'account_id'           VALUE :OLD.account_id,
             'payment_date'         VALUE :OLD.payment_date,
             'payment_amount'       VALUE :OLD.payment_amount,
             'remaining_balance'    VALUE :OLD.remaining_balance,
             'payment_status'       VALUE :OLD.payment_status,
             'late_fee'             VALUE :OLD.late_fee,
             'account_cut_off_date' VALUE :OLD.account_cut_off_date
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'payment_id'           VALUE :NEW.payment_id,
             'loan_id'              VALUE :NEW.loan_id,
             'customer_id'          VALUE :NEW.customer_id,
             'account_id'           VALUE :NEW.account_id,
             'payment_date'         VALUE :NEW.payment_date,
             'payment_amount'       VALUE :NEW.payment_amount,
             'remaining_balance'    VALUE :NEW.remaining_balance,
             'payment_status'       VALUE :NEW.payment_status,
             'late_fee'             VALUE :NEW.late_fee,
             'account_cut_off_date' VALUE :NEW.account_cut_off_date
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'LOAN_PAYMENT', v_op, v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_external_customer
AFTER INSERT OR UPDATE OR DELETE ON external_customer
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'ecustomer_id'   VALUE :OLD.ecustomer_id,
             'first_name'     VALUE :OLD.first_name,
             'last_name'      VALUE :OLD.last_name,
             'bank_name'      VALUE :OLD.bank_name,
             'iban_number'    VALUE :OLD.iban_number,
             'account_number' VALUE :OLD.account_number
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'ecustomer_id'   VALUE :NEW.ecustomer_id,
             'first_name'     VALUE :NEW.first_name,
             'last_name'      VALUE :NEW.last_name,
             'bank_name'      VALUE :NEW.bank_name,
             'iban_number'    VALUE :NEW.iban_number,
             'account_number' VALUE :NEW.account_number
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'EXTERNAL_CUSTOMER', v_op, v_old, v_new);
END;
/

CREATE OR REPLACE TRIGGER trg_audit_transaction
AFTER INSERT OR UPDATE OR DELETE ON transaction
FOR EACH ROW
DECLARE
  v_op  VARCHAR2(10);
  v_old CLOB;
  v_new CLOB;
BEGIN
  IF INSERTING THEN
    v_op := 'INSERT';
  ELSIF UPDATING THEN
    v_op := 'UPDATE';
  ELSE
    v_op := 'DELETE';
  END IF;

  IF NOT INSERTING THEN
    SELECT JSON_OBJECT(
             'transaction_id'      VALUE :OLD.transaction_id,
             'transaction_date'    VALUE :OLD.transaction_date,
             'transaction_type'    VALUE :OLD.transaction_type,
             'amount'              VALUE :OLD.amount,
             'description'         VALUE :OLD.description,
             'sender_account_id'   VALUE :OLD.sender_account_id,
             'receiver_account_id' VALUE :OLD.receiver_account_id,
             'ecustomer_id'        VALUE :OLD.ecustomer_id,
             'card_id'             VALUE :OLD.card_id,
             'employee_id'         VALUE :OLD.employee_id
             RETURNING VARCHAR2(4000))
      INTO v_old FROM dual;
  END IF;

  IF NOT DELETING THEN
    SELECT JSON_OBJECT(
             'transaction_id'      VALUE :NEW.transaction_id,
             'transaction_date'    VALUE :NEW.transaction_date,
             'transaction_type'    VALUE :NEW.transaction_type,
             'amount'              VALUE :NEW.amount,
             'description'         VALUE :NEW.description,
             'sender_account_id'   VALUE :NEW.sender_account_id,
             'receiver_account_id' VALUE :NEW.receiver_account_id,
             'ecustomer_id'        VALUE :NEW.ecustomer_id,
             'card_id'             VALUE :NEW.card_id,
             'employee_id'         VALUE :NEW.employee_id
             RETURNING VARCHAR2(4000))
      INTO v_new FROM dual;
  END IF;

  INSERT INTO audit_log (log_id, table_name, operation_type, old_values, new_values)
  VALUES (seq_audit_log.NEXTVAL, 'TRANSACTION', v_op, v_old, v_new);
END;
/

-- tests
SELECT log_id,
       operation_type,
       JSON_VALUE(old_values, '$.account_id') AS old_id,
       JSON_VALUE(new_values, '$.account_id') AS new_id
FROM audit_log
WHERE table_name = 'ACCOUNT'
ORDER BY log_id DESC;
-- check: all audit triggers should be ENABLED
SELECT trigger_name, table_name, status
  FROM user_triggers
 WHERE trigger_name LIKE 'TRG_AUDIT%'
 ORDER BY table_name;
 
-- account test
-- step 1: make changes on the account table (insert, 3 updates, delete)
INSERT INTO account (account_id, account_number, account_type, balance, opening_date, branch_id)
VALUES (1005, '1005', 'SAVINGS', 0, SYSDATE, 1);

UPDATE account SET balance = 2500 WHERE account_id = 1005;

UPDATE account SET account_type = 'CHECKING' WHERE account_id = 1005;

-- balance back to 0, so trg_account_no_delete allows the delete
UPDATE account SET balance = 0 WHERE account_id = 1005;

DELETE FROM account WHERE account_id = 1005;

COMMIT;

-- step 2: the log of account table, newest first
SELECT log_id, operation_type, old_values, new_values
  FROM audit_log
 WHERE table_name = 'ACCOUNT'
   AND COALESCE(JSON_VALUE(new_values, '$.account_id'),
                JSON_VALUE(old_values, '$.account_id')) = '1005'
 ORDER BY log_id DESC;


SELECT log_id, operation_type, db_user, os_user
  FROM audit_log
 WHERE table_name = 'ACCOUNT'
 ORDER BY log_id DESC;
-- everything logged so far
SELECT log_id, table_name, operation_type, operation_time, db_user
  FROM audit_log
 ORDER BY log_id DESC;

----------------------- extra queries -----------------------
-- all triggers and their status (every row should be ENABLED)
SELECT trigger_name, table_name, status FROM user_triggers ORDER BY table_name;

-- all compiled objects (every row should be VALID)
SELECT object_name, object_type, status FROM user_objects
WHERE object_type IN ('TRIGGER', 'FUNCTION')
ORDER BY object_type, object_name;

------------------------------------------------------------------------
-- 2.6 all modifications that concern account 1001, newest first
------------------------------------------------------------------------
SELECT log_id,
       operation_type,
       TO_CHAR(operation_time, 'YYYY-MM-DD HH24:MI:SS.FF3') AS operation_time,
       db_user,
       JSON_VALUE(old_values, '$.balance') AS old_balance,
       JSON_VALUE(new_values, '$.balance') AS new_balance,
       old_values,
       new_values
  FROM audit_log
 WHERE table_name = 'ACCOUNT'
   AND COALESCE(JSON_VALUE(new_values, '$.account_id'),
                JSON_VALUE(old_values, '$.account_id')) = '1001'
 ORDER BY operation_time DESC, log_id DESC;

