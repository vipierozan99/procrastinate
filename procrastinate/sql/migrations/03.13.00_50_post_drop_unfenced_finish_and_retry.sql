-- Migration: Drop the versions of finish_job and retry_job replaced by
-- procrastinate_finish_job_v2 and procrastinate_retry_job_v3
DROP FUNCTION IF EXISTS procrastinate_finish_job_v1(bigint, procrastinate_job_status, boolean);
DROP FUNCTION IF EXISTS procrastinate_retry_job_v2(bigint, timestamp with time zone, integer, character varying, character varying);
