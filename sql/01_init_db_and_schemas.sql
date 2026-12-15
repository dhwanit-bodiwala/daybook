IF DB_ID(N'DaybookDB') IS NULL
    BEGIN
        CREATE DATABASE DaybookDB;
    END


GO
USE DaybookDB;


GO
IF SCHEMA_ID(N'meta') IS NULL
    BEGIN
        EXECUTE sp_executesql N'create schema meta;';
    END


GO
IF SCHEMA_ID(N'raw') IS NULL
    BEGIN
        EXECUTE sp_executesql N'create schema raw;';
    END


GO
IF SCHEMA_ID(N'clean') IS NULL
    BEGIN
        EXECUTE sp_executesql N'create schema clean;';
    END


GO
IF SCHEMA_ID(N'quarantine') IS NULL
    BEGIN
        EXECUTE sp_executesql N'create schema quarantine;';
    END


GO
IF SCHEMA_ID(N'mart') IS NULL
    BEGIN
        EXECUTE sp_executesql N'create schema mart;';
    END


GO