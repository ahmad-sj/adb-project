
-------------------------------------------------------------
-- helper commands 
-------------------------------------------------------------

-- check datafiles of table space
SELECT file_name,
       ROUND(bytes / 1024 / 1024) AS size_mb,
       autoextensible,
       ROUND(maxbytes / 1024 / 1024) AS maxsize_mb
FROM dba_data_files
WHERE tablespace_name = 'HOMEWORKTS';


-- create tablespace with logging options
CREATE TABLESPACE homeworkts
DATAFILE
  '/opt/oracle/oradata/ORCLCDB/ORCLPDB1/testts.dbf' SIZE 1000M AUTOEXTEND ON NEXT 10M MAXSIZE 2000M

LOGGING
EXTENT MANAGEMENT LOCAL
SEGMENT SPACE MANAGEMENT AUTO;


-- check the current auto-extend increment for datafiles
SELECT file_name,
       autoextensible,
       increment_by * (
         SELECT TO_NUMBER(value) FROM v$parameter WHERE name = 'db_block_size'
       ) / 1024 / 1024 AS next_mb
FROM dba_data_files
WHERE tablespace_name = 'HOMEWORKTS';

-- check the logging setting of tablespace after creating it
SELECT tablespace_name, logging
FROM dba_tablespaces
WHERE tablespace_name = 'HOMEWORKTS';


-- view tablespaces info
SELECT
    tablespace_name,
    status,
    contents,
    extent_management,
    allocation_type,
    segment_space_management,
    bigfile,
    encrypted,
    retention
FROM
    dba_tablespaces
ORDER BY
    tablespace_name;
	
	
	
-- another solution for 1.3 question using a sub query
SELECT
    df.tablespace_name,
    ROUND(ts_totals.total_bytes / 1024 / 1024, 2) AS total_size_mb,
    df.file_name,
    ROUND(df.bytes / 1024 / 1024, 2) AS file_size_mb
FROM
    dba_data_files df
JOIN (
    SELECT
        tablespace_name,
        SUM(bytes) AS total_bytes
    FROM
        dba_data_files
    GROUP BY
        tablespace_name
) ts_totals
    ON df.tablespace_name = ts_totals.tablespace_name
ORDER BY
    df.tablespace_name,
    df.file_name;
	
	
	



-- view tables
SELECT table_name 
FROM user_tables 
ORDER BY table_name;

	
	

DROP TABLE test_user.test_table;
DROP TABLE test_user.test_table PURGE;
DROP USER test_user CASCADE;
DROP INDEX index_name;
	
-- 1. Set the default tablespace for new objects
ALTER USER test_user DEFAULT TABLESPACE test_tablespace;

-- 2. Grant space quota so the user can actually store data in it
ALTER USER test_user QUOTA UNLIMITED ON test_tablespace;


SELECT owner, table_name 
FROM dba_tables 
WHERE owner NOT IN ('SYS', 'SYSTEM', 'OUTLN', 'DBSNMP', 'APPQOSSYS', 'AUDSYS', 'CTXSYS', 'DVSYS', 'GSMADMIN_INTERNAL')
ORDER BY owner, table_name;


GRANT CREATE ANY INDEX TO homework_role;
REVOKE CREATE ANY INDEX FROM homework_role;

-- view indexes for a table
SELECT index_name, column_name 
FROM user_ind_columns 
WHERE table_name = 'TEST_TABLE'; -- Use uppercase for the table name

-- viewing tables
-- Tables Owned by Your Current User
SELECT table_name 
FROM user_tables 
ORDER BY table_name;

-- All Tables Accessible to You
SELECT owner, table_name 
FROM all_tables 
ORDER BY owner, table_name;

-- Every Table in the Entire Database
SELECT owner, table_name 
FROM dba_tables 
WHERE owner NOT IN ('SYS', 'SYSTEM', 'OUTLN', 'DBSNMP', 'APPQOSSYS')
ORDER BY owner, table_name;


-- 1. Set the default tablespace for new objects
ALTER USER your_username DEFAULT TABLESPACE your_tablespace_name;

-- 2. Grant space quota so the user can actually store data in it
ALTER USER your_username QUOTA UNLIMITED ON your_tablespace_name;

-- If you also need to assign a specific temporary tablespace for sorting and temporary tables
ALTER USER your_username TEMPORARY TABLESPACE temp_tablespace_name;

-- view directories
SELECT * FROM all_directories;

-- show current instance name
SHOW CON_NAME;


[oracle@9c8f01b11d1a ~]$ echo $ORACLE_SID
[oracle@9c8f01b11d1a ~]$ cat /etc/oratab


-- checking what services are provided by the database server
[oracle@9c8f01b11d1a ~]$ lsnrctl status

-- setting environment varaibles to connect to sqlplus 
-- in oracle 11
[oracle@72e6bf38ebcc ~]$ export ORACLE_SID=EE 
[oracle@72e6bf38ebcc ~]$ export ORACLE_HOME=/u01/app/oracle/product/11.2.0/EE --only oracle 11
[oracle@72e6bf38ebcc ~]$ export PATH=$ORACLE_HOME/bin:$PATH
[oracle@72e6bf38ebcc ~]$ sqlplus / as sysdba

-- in oracle 12c
[oracle@72e6bf38ebcc ~]$ export ORACLE_HOME=/opt/oracle/product/12.2.0.1/dbhome_1
[oracle@72e6bf38ebcc ~]$ export PATH=$ORACLE_HOME/bin:$PATH

-- example of using expdp
-- in oracle 11
[oracle@72e6bf38ebcc ~]$ expdp system/Oracle123 \
  SCHEMAS=homeworku \
  CONTENT=METADATA_ONLY \
  DIRECTORY=dp_homework \
  DUMPFILE=homeworku_meta.dmp \
  LOGFILE=homeworku_meta.log
  
-- in oracle 12c
expdp username/password@//localhost:1521/SERVICE_NAME \
  SCHEMAS=target_schema \
  DIRECTORY=DATA_PUMP_DIR \
  DUMPFILE=schema_metadata.dmp \
  LOGFILE=schema_metadata.log \
  CONTENT=METADATA_ONLY

--------------------------------------------------------------

-- displays all roles granted to the user homeworku
SELECT *
FROM dba_role_privs
WHERE grantee = 'HOMEWORKU';

-- displays all privileges granted to roles on the table named TEST_TABLE,
SELECT * FROM role_tab_privs
WHERE table_name = 'TEST_TABLE';

------------------------------------------------------------

-- Switch to a specific Pluggable Database (PDB)
ALTER SESSION SET CONTAINER = ORCLPDB1;

-- Switch back to the Root Container
ALTER SESSION SET CONTAINER = CDB$ROOT;