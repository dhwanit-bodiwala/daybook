USE DaybookDB;


GO
WITH test_dates
AS   (SELECT CAST ('2009-01-01' AS DATE) AS curr_date
      UNION ALL
      SELECT dateadd(day, 1, curr_date)
      FROM   test_dates
      WHERE  curr_date < CAST ('2012-12-31' AS DATE))
INSERT INTO mart.dim_date (
    full_date,
    date_key,
    year,
    quarter,
    month,
    day_of_month,
    day_of_week,
    is_weekend,
    month_name,
    day_name
)
SELECT curr_date,
       CAST (CONVERT (CHAR (8), curr_date, 112) AS INT) AS date_key,
       year(curr_date) AS year,
       DATEPART(QUARTER, curr_date) AS quarter,
       month(curr_date) AS month,
       day(curr_date) AS day_of_month,
       DATEPART(WEEKDAY, curr_date) AS day_of_week,
       (CASE WHEN DATEPART(WEEKDAY, curr_date) IN (
           1,
           7
       ) THEN 1 ELSE 0 END) AS is_weekend,
       datename(month, curr_date) AS month_name,
       datename(WEEKDAY, curr_date) AS day_name
FROM   test_dates
WHERE  NOT EXISTS (SELECT 1
                   FROM   mart.dim_date AS d
                   WHERE  d.full_date = test_dates.curr_date)
OPTION (
    MAXRECURSION 0
);