SELECT
    current_database() AS database_name,
    current_setting('server_version') AS pg_version,
    (SELECT count(*) FROM lab.customers) AS customer_count,
    (
        SELECT string_agg(indexdef, ' | ' ORDER BY indexname)
        FROM pg_indexes
        WHERE schemaname = 'lab'
          AND tablename = 'customers'
    ) AS available_indexes;
