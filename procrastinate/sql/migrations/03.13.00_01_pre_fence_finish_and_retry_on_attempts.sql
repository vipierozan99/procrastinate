-- Migration: Add versions of finish_job and retry_job that only apply to the attempt
-- that the caller fetched. A worker that was presumed stalled and whose job was
-- given to another worker must not finish or retry the job that worker now runs.
-- Every transition out of "doing" (and from "failed" back to "todo") increments
-- "attempts", and fetching a job does not, so a job whose "attempts" still has the
-- value the caller read has not moved on since. When expected_attempts is NULL,
-- the functions behave like the previous versions. When it is set and the job has
-- moved on (or has the wrong status), they change nothing and return false
-- instead of raising.
CREATE FUNCTION procrastinate_finish_job_v2(
    job_id bigint,
    end_status procrastinate_job_status,
    delete_job boolean,
    expected_attempts integer
)
    RETURNS boolean
    LANGUAGE plpgsql
AS $$
DECLARE
    _job_id bigint;
BEGIN
    IF end_status NOT IN ('succeeded', 'failed', 'aborted') THEN
        RAISE 'End status should be either "succeeded", "failed" or "aborted" (job id: %)', job_id;
    END IF;
    IF delete_job THEN
        DELETE FROM procrastinate_jobs
        WHERE id = job_id
            AND status IN ('todo', 'doing')
            AND (expected_attempts IS NULL OR attempts = expected_attempts)
        RETURNING id INTO _job_id;
    ELSE
        UPDATE procrastinate_jobs
        SET status = end_status,
            abort_requested = false,
            attempts = CASE status
                WHEN 'doing' THEN attempts + 1 ELSE attempts
            END
        WHERE id = job_id
            AND status IN ('todo', 'doing')
            AND (expected_attempts IS NULL OR attempts = expected_attempts)
        RETURNING id INTO _job_id;
    END IF;
    IF _job_id IS NULL THEN
        IF expected_attempts IS NOT NULL THEN
            RETURN false;
        END IF;
        RAISE 'Job was not found or not in "doing" or "todo" status (job id: %)', job_id;
    END IF;
    RETURN true;
END;
$$;

CREATE FUNCTION procrastinate_retry_job_v3(
    job_id bigint,
    retry_at timestamp with time zone,
    new_priority integer,
    new_queue_name character varying,
    new_lock character varying,
    expected_attempts integer
) RETURNS boolean LANGUAGE plpgsql AS $$
DECLARE
    _job_id bigint;
    _abort_requested boolean;
    _current_status procrastinate_job_status;
BEGIN
    SELECT status, abort_requested FROM procrastinate_jobs
    WHERE id = job_id
        AND status IN ('doing', 'failed')
        AND (expected_attempts IS NULL OR attempts = expected_attempts)
    FOR UPDATE
    INTO _current_status, _abort_requested;
    IF _current_status IS NULL AND expected_attempts IS NOT NULL THEN
        RETURN false;
    END IF;
    IF _current_status = 'doing' AND _abort_requested THEN
        UPDATE procrastinate_jobs
        SET status = 'failed'::procrastinate_job_status
        WHERE id = job_id AND status = 'doing'
        RETURNING id INTO _job_id;
    ELSE
        BEGIN
            UPDATE procrastinate_jobs
            SET status = 'todo'::procrastinate_job_status,
                attempts = attempts + 1,
                scheduled_at = retry_at,
                priority = COALESCE(new_priority, priority),
                queue_name = COALESCE(new_queue_name, queue_name),
                lock = COALESCE(new_lock, lock)
            WHERE id = job_id AND status IN ('doing', 'failed')
            RETURNING id INTO _job_id;
        EXCEPTION WHEN unique_violation THEN
            -- Another job with the same queueing lock is already waiting in "todo",
            -- and it will do the same work. A "doing" job that cannot be retried
            -- is closed as failed, otherwise it would keep its lock forever.
            -- A "failed" job holds no lock, so the error is raised as before.
            IF _current_status IS DISTINCT FROM 'doing' THEN
                RAISE;
            END IF;
            UPDATE procrastinate_jobs
            SET status = 'failed'::procrastinate_job_status,
                attempts = attempts + 1
            WHERE id = job_id AND status = 'doing'
            RETURNING id INTO _job_id;
        END;
    END IF;

    IF _job_id IS NULL THEN
        RAISE 'Job was not found or has an invalid status to retry (job id: %)', job_id;
    END IF;

    RETURN true;
END;
$$;
