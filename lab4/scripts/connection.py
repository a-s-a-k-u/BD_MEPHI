import os

# Остальные параметры подключения psycopg2 читает из PGHOST, PGPORT,
# PGUSER, PGPASSWORD или файла pgpass.conf.
configure = {"dbname": os.environ.get("PGDATABASE", "lab4")}
