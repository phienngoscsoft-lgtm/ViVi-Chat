-- V31__add_profile_fields.sql
-- Add department, job_title, and work_email to users table
ALTER TABLE users ADD COLUMN department VARCHAR(255);
ALTER TABLE users ADD COLUMN job_title VARCHAR(255);
ALTER TABLE users ADD COLUMN work_email VARCHAR(255);
