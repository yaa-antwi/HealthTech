BEGIN;

ALTER TABLE reporting.refresh_run
    ADD CONSTRAINT chk_refresh_run_completion
    CHECK (
        (status = 'running' AND finished_at IS NULL)
        OR
        (status IN ('succeeded', 'failed') AND finished_at IS NOT NULL)
    );

ALTER TABLE reporting.refresh_run
    ADD CONSTRAINT chk_refresh_run_failed_error
    CHECK (
        status <> 'failed'
        OR (
            error_message IS NOT NULL
            AND BTRIM(error_message) <> ''
        )
    );

COMMIT;
