-----------------------------------------------------
-- creating a user for testing
-----------------------------------------------------

-- creating a test user to try accessing its tables from another user
-- on sys side
CREATE tablespace test_tablespace
DATAFILE
'/opt/oracle/oradata/ORCLCDB/ORCLPDB1/test_tablespace_01.dbf' SIZE 10M AUTOEXTEND ON NEXT 10M MAXSIZE 100M
ONLINE
PERMANENT;

CREATE USER test_user
IDENTIFIED BY "Test_user123"
DEFAULT TABLESPACE test_tablespace
QUOTA UNLIMITED ON test_tablespace;

GRANT CREATE SESSION, CREATE TABLE TO test_user;

-- creating a new table under "test_user" schema and in its tablespace (test_tablespace)
Create TABLE test_user.test_table(
    id NUMBER PRIMARY KEY,
    item_name VARCHAR2(100) NOT NULL
)
TABLESPACE test_tablespace;

GRANT INSERT ON test_user.test_table TO test_user;

INSERT INTO test_user.test_table (id, item_name) VALUES (1, 'Initial Item 1');

/* In Oracle, every user session operates in transaction isolation.
Until test_user runs COMMIT;, any newly inserted rows are only visible to that specific session
—every other user (and even a second connection from the same user) will see the table as empty.*/
COMMIT;
