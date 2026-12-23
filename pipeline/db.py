import os
import pyodbc
from dotenv import load_dotenv

load_dotenv()
db_host = os.getenv("DB_HOST",default='localhost')
win_host_port = os.getenv("WIN_HOST_PORT",default='1434')
db_name = os.getenv("DB_NAME",default='DaybookDB')
db_user = os.getenv("DB_USER",default='sa')
sa_password = os.getenv("SA_PASSWORD")
odbc_driver = os.getenv("ODBC_DRIVER",default='ODBC Driver 18 for SQL Server')


def get_connection(autocommit: bool = False) -> pyodbc.Connection:
    if not sa_password:
        raise ValueError('SA_PASSWORD is not set in .env')

    conn_str = (
        f"DRIVER={{{odbc_driver}}};"
        f"SERVER={db_host},{win_host_port};"
        f"UID={db_user};"
        f"PWD={sa_password};"
        f"DATABASE={db_name};"
        "Encrypt=yes;"
        "TrustServerCertificate=yes;"
    )

    return pyodbc.connect(conn_str,autocommit=autocommit)


if __name__ == '__main__':
    with get_connection() as conn:
        cur = conn.cursor()
        cur.execute('SELECT DB_NAME(), COUNT(*) FROM meta.pipeline_runs;')
        row = cur.fetchone()

        print(row)