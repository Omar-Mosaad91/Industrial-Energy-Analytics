CREATE DATABASE EnergyDW;

USE EnergyDW;
GO

CREATE TABLE stg_fact_energy (
    AssetId              NVARCHAR(50),
    window_start_utc     NVARCHAR(50),
    DateKeyUtc           NVARCHAR(50),
    TimeKeyUtc           NVARCHAR(50),
    WindowStartLocal     NVARCHAR(50),
    HourLocal            NVARCHAR(50),
    DateLocal            NVARCHAR(50),
    Energy_kWh_15m       NVARCHAR(50),
    Demand_kW            NVARCHAR(50),
    AvgPower_kW_15m      NVARCHAR(50),
    Minutes              NVARCHAR(50),
    SecondsObserved      NVARCHAR(50),
    DataCoveragePct      NVARCHAR(50),
    IsReliableWindow     NVARCHAR(50),
    SecondsReliable      NVARCHAR(50),
    ReliableCoveragePct  NVARCHAR(50)
);

BULK INSERT stg_fact_energy
FROM 'D:\Downloads\Final Project\fact_energy.csv'
WITH (
    FIRSTROW = 2,
    FIELDTERMINATOR = ',',
    ROWTERMINATOR = '0x0a',
    TABLOCK
);



UPDATE stg_fact_energy
SET ReliableCoveragePct = REPLACE(ReliableCoveragePct, CHAR(13), '');



USE EnergyDW;
GO

CREATE TABLE dim_asset (
    AssetId                   VARCHAR(50)  NOT NULL PRIMARY KEY,
    asset_type                VARCHAR(50),
    em_manufacturer           NVARCHAR(50),
    em_model                  VARCHAR(50),
    em_communication_protocol VARCHAR(50),
    em_acquisition_pathway    VARCHAR(50),
    stream_start_utc          DATETIME2(0),
    stream_end_utc            DATETIME2(0),
    is_submeter               BIT
);

INSERT INTO dim_asset
SELECT
    AssetId,
    asset_type,
    em_manufacturer,
    em_model,
    em_communication_protocol,
    em_acquisition_pathway,
    TRY_CONVERT(DATETIME2(0), stream_start_utc, 101),
    TRY_CONVERT(DATETIME2(0), stream_end_utc, 101),
    CASE WHEN UPPER(is_submeter) = 'TRUE' THEN 1 ELSE 0 END
FROM stg_dim_asset;

SELECT COUNT(*) AS total_rows,
       SUM(CASE WHEN stream_start_utc IS NULL THEN 1 ELSE 0 END) AS null_start,
       SUM(CASE WHEN stream_end_utc   IS NULL THEN 1 ELSE 0 END) AS null_end
FROM dim_asset;


CREATE TABLE dim_date (
    DateKey      INT         NOT NULL PRIMARY KEY,   -- 20241231
    FullDate     DATE        NOT NULL,
    [Year]       SMALLINT,
    [Quarter]    TINYINT,
    [Month]      TINYINT,
    MonthName    VARCHAR(15),
    [Day]        TINYINT,
    DayOfWeekNum TINYINT,       -- 1=Monday ... 7=Sunday
    DayName      VARCHAR(15),
    IsWeekend    BIT
);

SET DATEFIRST 1; 

WITH d AS (
    SELECT CAST('2024-12-01' AS DATE) AS dt
    UNION ALL
    SELECT DATEADD(DAY, 1, dt) FROM d WHERE dt < '2026-01-31'
)
INSERT INTO dim_date
SELECT
    CONVERT(INT, FORMAT(dt, 'yyyyMMdd')),
    dt,
    YEAR(dt),
    DATEPART(QUARTER, dt),
    MONTH(dt),
    DATENAME(MONTH, dt),
    DAY(dt),
    DATEPART(WEEKDAY, dt),
    DATENAME(WEEKDAY, dt),
    CASE WHEN DATEPART(WEEKDAY, dt) IN (6, 7) THEN 1 ELSE 0 END
FROM d
OPTION (MAXRECURSION 1000);

CREATE TABLE dim_time (
    TimeKey    INT         NOT NULL PRIMARY KEY,   -- 164500 = 16:45:00
    TimeValue  TIME(0)     NOT NULL,
    [Hour]     TINYINT,
    [Minute]   TINYINT,
    Shift      VARCHAR(10)
);

WITH t AS (
    SELECT 0 AS n
    UNION ALL
    SELECT n + 1 FROM t WHERE n < 95
)
INSERT INTO dim_time
SELECT
    (n / 4) * 10000 + ((n % 4) * 15) * 100,                  -- TimeKey
    CAST(DATEADD(MINUTE, n * 15, CAST('00:00' AS TIME)) AS TIME(0)),
    n / 4,                                                   -- Hour
    (n % 4) * 15,                                            -- Minute
    CASE WHEN n / 4 BETWEEN 6 AND 21 THEN 'Day' ELSE 'Night' END
FROM t
OPTION (MAXRECURSION 100);

SELECT COUNT(*) AS total_rows FROM dim_time;

SELECT * FROM dim_time WHERE TimeKey IN (0, 83000, 164500, 234500);




CREATE TABLE fact_energy (
    AssetId              VARCHAR(50)  NOT NULL,
    window_start_utc     DATETIME2(0) NOT NULL,
    DateKeyUtc           INT          NOT NULL,
    TimeKeyUtc           INT          NOT NULL,
    WindowStartLocal     DATETIME2(0),
    HourLocal            TINYINT,
    DateLocal            DATE,
    Energy_kWh_15m       FLOAT,
    Demand_kW            FLOAT,
    AvgPower_kW_15m      FLOAT,
    Minutes              TINYINT,
    SecondsObserved      SMALLINT,
    DataCoveragePct      FLOAT,
    IsReliableWindow     BIT,
    SecondsReliable      SMALLINT,
    ReliableCoveragePct  FLOAT,
    CONSTRAINT PK_fact_energy PRIMARY KEY (AssetId, window_start_utc)
);



INSERT INTO fact_energy
SELECT
    AssetId,
    TRY_CAST(window_start_utc AS DATETIME2(0)),
    TRY_CAST(DateKeyUtc AS INT),
    TRY_CAST(TimeKeyUtc AS INT),
    TRY_CAST(WindowStartLocal AS DATETIME2(0)),
    TRY_CAST(TRY_CAST(HourLocal AS FLOAT) AS TINYINT),
    TRY_CAST(DateLocal AS DATE),
    TRY_CAST(Energy_kWh_15m AS FLOAT),
    TRY_CAST(Demand_kW AS FLOAT),
    TRY_CAST(AvgPower_kW_15m AS FLOAT),
    TRY_CAST(TRY_CAST(Minutes AS FLOAT) AS TINYINT),
    TRY_CAST(TRY_CAST(SecondsObserved AS FLOAT) AS SMALLINT),
    TRY_CAST(DataCoveragePct AS FLOAT),
    TRY_CAST(IsReliableWindow AS BIT),
    TRY_CAST(TRY_CAST(SecondsReliable AS FLOAT) AS SMALLINT),
    TRY_CAST(ReliableCoveragePct AS FLOAT)
FROM stg_fact_energy;

SELECT 
    COUNT(*)                                                  AS total_rows,
    SUM(CASE WHEN window_start_utc IS NULL THEN 1 ELSE 0 END) AS null_window,
    SUM(CASE WHEN Energy_kWh_15m  IS NULL THEN 1 ELSE 0 END)  AS null_energy,
    SUM(CASE WHEN Minutes         IS NULL THEN 1 ELSE 0 END)  AS null_minutes,
    SUM(CASE WHEN SecondsObserved IS NULL THEN 1 ELSE 0 END)  AS null_secobs
FROM fact_energy;

