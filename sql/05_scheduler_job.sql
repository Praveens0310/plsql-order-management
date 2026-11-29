-- 05 — Scheduler job: daily sales summary for yesterday, 01:00 daily.
-- (The same job is documented as a scheduled process in the
-- etl-environment-migration repo's docs/SCHEDULED_PROCESSES_RUNBOOK.md.)
BEGIN
    DBMS_SCHEDULER.CREATE_JOB(
        job_name        => 'JOB_DAILY_SALES_SUMMARY',
        job_type        => 'PLSQL_BLOCK',
        job_action      => 'BEGIN pkg_order_mgmt.sp_daily_sales_summary(TRUNC(SYSDATE - 1)); END;',
        start_date      => SYSTIMESTAMP,
        repeat_interval => 'FREQ=DAILY; BYHOUR=1',
        enabled         => TRUE,
        comments        => 'Daily sales summary for yesterday.'
    );
END;
/
