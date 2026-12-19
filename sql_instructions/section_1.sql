-- ##################################
-- 1. Oracle Section
-- ##################################

------------------------------------------------------------------------
-- 1.1 create "homeworkts" table space with 3 datafiles
------------------------------------------------------------------------
CREATE TABLESPACE homeworkts
DATAFILE
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/homeworkts_01.dbf' SIZE 1000M AUTOEXTEND ON NEXT 10M MAXSIZE 2000M,
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/homeworkts_02.dbf' SIZE 1000M AUTOEXTEND ON NEXT 10M MAXSIZE 2000M,
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/homeworkts_03.dbf' SIZE 1000M AUTOEXTEND ON NEXT 10M MAXSIZE 2000M
ONLINE
PERMANENT;

------------------------------------------------------------------------
-- 1.2 extend datafile size
------------------------------------------------------------------------
-- 1.2.1 adding a new DATAFILE (Recomended method)
ALTER TABLESPACE homeworkts
ADD DATAFILE
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/homeworkts_04.dbf' SIZE 1000M AUTOEXTEND ON NEXT 10M MAXSIZE 2000M;
  
-- 1.2.2 increasing MAXSIZE
ALTER DATABASE DATAFILE
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/homeworkts_01.dbf' AUTOEXTEND ON NEXT 10M MAXSIZE 4000M;

------------------------------------------------------------------------
-- 1.3 view files of each tablespace with its total size
------------------------------------------------------------------------
SELECT
    df.tablespace_name AS "Tablespace Name",
    ROUND(SUM(df.bytes) OVER (PARTITION BY df.tablespace_name) / 1024 / 1024, 2) AS "Total Size (MB)",
    df.file_name AS "Physical File Path",
    ROUND(df.bytes / 1024 / 1024, 2) AS "File Size (MB)",
    ROUND(maxbytes / 1024 / 1024) AS "Max Size (MB)"
FROM
    dba_data_files df
ORDER BY
    df.tablespace_name,
    df.file_name;

------------------------------------------------------------------------
-- 1.4 create profile named "homeworkpf"
------------------------------------------------------------------------
CREATE PROFILE homeworkpf LIMIT
  PASSWORD_LIFE_TIME   30
  FAILED_LOGIN_ATTEMPTS 3
  PASSWORD_LOCK_TIME   1
  IDLE_TIME            15
  SESSIONS_PER_USER    2;

------------------------------------------------------------------------
-- 1.5 create user named "homeworku"
------------------------------------------------------------------------
CREATE USER homeworku
  IDENTIFIED BY "Homeworku123"
  DEFAULT TABLESPACE homeworkts
  QUOTA 100M ON homeworkts
  PROFILE homeworkpf;
  
GRANT CREATE SESSION, CREATE TABLE TO homeworku;

------------------------------------------------------------------------
-- 1.6 create a role and give it permessions
------------------------------------------------------------------------
CREATE ROLE homework_role;

GRANT CREATE SESSION, CREATE ANY INDEX TO homework_role;

/*
important note: you should create the test user and its tables BEFORE granting permmssions on it
check helpers folder.
*/
GRANT SELECT, INSERT, UPDATE, DELETE ON test_user.test_table TO homework_role;

GRANT homework_role TO homeworku;

-- tests

-- displays all roles granted to the user homeworku
SELECT *
FROM dba_role_privs
WHERE grantee = 'HOMEWORKU';

SELECT * FROM test_user.test_table;

INSERT INTO test_user.test_table (id, item_name) VALUES (2, 'Item2');
INSERT INTO test_user.test_table (id, item_name) VALUES (3, 'Item3');
UPDATE test_user.test_table SET item_name = 'Updated Item' WHERE id = 3;
DELETE FROM test_user.test_table WHERE id = 2;
COMMIT;

CREATE INDEX idx_test_table ON test_user.test_table (item_name);

----------------------- extra queries -----------------------
-- displays all privileges granted to roles on the table named TEST_TABLE,
SELECT * FROM role_tab_privs
WHERE table_name = 'TEST_TABLE';

-- view indexes for a table
SELECT index_name, column_name 
FROM user_ind_columns 
WHERE table_name = 'TEST_TABLE'; -- Use uppercase for the table name

------------------------------------------------------------------------
-- 1.7 force change redo log file (requires system privileges)
------------------------------------------------------------------------
-- view logs info
SELECT * FROM v$log;

/*
important note: next operation not allowed from within a pluggable database,
in a multitenant database (like oracle12c)
you should connect to db using SID=ORCLCDB or switch between sessions using these commands: 
ALTER SESSION SET CONTAINER = CDB$ROOT;
or
ALTER SESSION SET CONTAINER = ORCLPDB1;
*/
ALTER SYSTEM SWITCH LOGFILE;

------------------------------------------------------------------------
-- 1.8 backup homeworku without table data
------------------------------------------------------------------------
-- add directory info to database using sql commands
CREATE OR REPLACE DIRECTORY dp_homework
  AS '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/dpdump/homework';

-- check directory is created
SELECT * FROM all_directories;

GRANT READ, WRITE ON DIRECTORY dp_homework TO system;

-- open an interactive session with oracle container
docker exec -it <container name or id> bash

-- create backup dir on disk and adjust its owner and permissions
bash-4.2# mkdir -p /opt/oracle/oradata/ORCLCDB/ORCLPDB1/dpdump/homework
bash-4.2# chown -R oracle:oinstall /opt/oracle/oradata/ORCLCDB/ORCLPDB1/dpdump/homework
bash-4.2# chmod -R 775 /opt/oracle/oradata/ORCLCDB/ORCLPDB1/dpdump/homework
bash-4.2# su - oracle

-- setting environment varaibles so we can use expdp tool
[oracle@72e6bf38ebcc ~]$ export ORACLE_HOME=/opt/oracle/product/12.2.0.1/dbhome_1
[oracle@72e6bf38ebcc ~]$ export PATH=$ORACLE_HOME/bin:$PATH

-- use "expdp" tool to backup the data
[oracle@72e6bf38ebcc ~]$ expdp system/Oracle123@ORCLPDB1 \
  SCHEMAS=homeworku \
  CONTENT=METADATA_ONLY \
  DIRECTORY=dp_homework \
  DUMPFILE=homeworku_meta.dmp \
  LOGFILE=homeworku_meta.log	
  
-- copy backup folder from container to host
-- on host open terminal and execute:
docker cp orcl-db:/opt/oracle/oradata/ORCLCDB/ORCLPDB1/dpdump/homework C:/

 -----------------------------------------------------------------------
-- 1.9 build tables in homeworku schema
------------------------------------------------------------------------
CREATE TABLE branch (
    branch_id    NUMBER PRIMARY KEY,
    branch_code  VARCHAR2(20) NOT NULL UNIQUE,
    address      VARCHAR2(200),
    phone        VARCHAR2(30)
);

CREATE TABLE employee (
    employee_id  NUMBER PRIMARY KEY,
    first_name   VARCHAR2(50) NOT NULL,
    last_name    VARCHAR2(50) NOT NULL,
    position     VARCHAR2(60),
    branch_id    NUMBER NOT NULL,
    CONSTRAINT fk_emp_branch FOREIGN KEY (branch_id) REFERENCES branch(branch_id)
);

CREATE TABLE customer (
    customer_id    NUMBER PRIMARY KEY,
    first_name     VARCHAR2(50) NOT NULL,
    last_name      VARCHAR2(50) NOT NULL,
    date_of_birth  DATE,
    address        VARCHAR2(200),
    phone          VARCHAR2(30),
    email          VARCHAR2(100)
);

CREATE TABLE account (
    account_id      NUMBER PRIMARY KEY,
    account_number  VARCHAR2(30) NOT NULL UNIQUE,
    account_type    VARCHAR2(30) NOT NULL,
    balance         NUMBER(15,2) DEFAULT 0 NOT NULL,
    opening_date    DATE NOT NULL,
    branch_id       NUMBER NOT NULL,
    CONSTRAINT fk_acc_branch FOREIGN KEY (branch_id) REFERENCES branch(branch_id)
);

CREATE TABLE customer_account (
    customer_id     NUMBER NOT NULL,
    account_id      NUMBER NOT NULL,
    ownership_share NUMBER(5,2) NOT NULL,
    CONSTRAINT pk_cust_acc PRIMARY KEY (customer_id, account_id),
    CONSTRAINT fk_ca_customer FOREIGN KEY (customer_id) REFERENCES customer(customer_id),
    CONSTRAINT fk_ca_account FOREIGN KEY (account_id) REFERENCES account(account_id),
    CONSTRAINT chk_ownership_share CHECK (ownership_share > 0 AND ownership_share <= 100)
);

CREATE TABLE card (
    card_id          NUMBER PRIMARY KEY,
    card_number      VARCHAR2(25) NOT NULL UNIQUE,
    card_type        VARCHAR2(30) NOT NULL,
    expiration_date  DATE NOT NULL,
    cvv_code         VARCHAR2(10) NOT NULL,
    issue_date       DATE NOT NULL,
    card_status      VARCHAR2(20) NOT NULL,
    account_id       NUMBER NOT NULL,
    customer_id      NUMBER NOT NULL,
    CONSTRAINT fk_card_account FOREIGN KEY (account_id) REFERENCES account(account_id),
    CONSTRAINT fk_card_customer FOREIGN KEY (customer_id) REFERENCES customer(customer_id)
);

CREATE TABLE loan (
    loan_id          NUMBER PRIMARY KEY,
    loan_amount      NUMBER(15,2) NOT NULL,
    interest_rate    NUMBER(5,2) NOT NULL,
    term             NUMBER NOT NULL,
    application_date DATE NOT NULL,
    approval_status  VARCHAR2(20) NOT NULL,
    customer_id      NUMBER NOT NULL,
    CONSTRAINT fk_loan_customer FOREIGN KEY (customer_id) REFERENCES customer(customer_id)
);

CREATE TABLE loan_payment (
    payment_id           NUMBER PRIMARY KEY,
    loan_id              NUMBER NOT NULL,
    customer_id          NUMBER NOT NULL,
    account_id           NUMBER NOT NULL,
    payment_date         DATE NOT NULL,
    payment_amount       NUMBER(15,2) NOT NULL,
    remaining_balance    NUMBER(15,2) NOT NULL,
    payment_status       VARCHAR2(20) NOT NULL,
    late_fee             NUMBER(12,2),
    account_cut_off_date DATE,
    CONSTRAINT fk_lp_loan FOREIGN KEY (loan_id) REFERENCES loan(loan_id),
    CONSTRAINT fk_lp_customer FOREIGN KEY (customer_id) REFERENCES customer(customer_id),
    CONSTRAINT fk_lp_account FOREIGN KEY (account_id) REFERENCES account(account_id)
);

CREATE TABLE external_customer (
    ecustomer_id   NUMBER PRIMARY KEY,
    first_name     VARCHAR2(50) NOT NULL,
    last_name      VARCHAR2(50) NOT NULL,
    bank_name      VARCHAR2(100) NOT NULL,
    iban_number    VARCHAR2(40),
    account_number VARCHAR2(30) NOT NULL
);

CREATE TABLE transaction (
    transaction_id      NUMBER PRIMARY KEY,
    transaction_date    DATE NOT NULL,
    transaction_type    VARCHAR2(20) NOT NULL,
    amount              NUMBER(15,2) NOT NULL,
    description         VARCHAR2(250),
    sender_account_id   NUMBER NOT NULL,
    receiver_account_id NUMBER,
    ecustomer_id        NUMBER,
    card_id             NUMBER,
    employee_id         NUMBER,
    CONSTRAINT chk_tx_type CHECK (transaction_type IN ('WITHDRAWAL', 'TRANSFER', 'DEPOSIT')),
    CONSTRAINT fk_tx_sender_acc FOREIGN KEY (sender_account_id) REFERENCES account(account_id),
    CONSTRAINT fk_tx_receiver_acc FOREIGN KEY (receiver_account_id) REFERENCES account(account_id),
    CONSTRAINT fk_tx_ext_cust FOREIGN KEY (ecustomer_id) REFERENCES external_customer(ecustomer_id),
    CONSTRAINT fk_tx_card FOREIGN KEY (card_id) REFERENCES card(card_id),
    CONSTRAINT fk_tx_employee FOREIGN KEY (employee_id) REFERENCES employee(employee_id)
);

-- note: check helper folder for seeding data