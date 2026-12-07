-- Table to store last known active server time for anti-clock-rollback checks
CREATE TABLE IF NOT EXISTS system_license_audit (
    id INT PRIMARY KEY DEFAULT 1,
    last_active_at TIMESTAMP WITH TIME ZONE NOT NULL,
    license_status VARCHAR(50) NOT NULL DEFAULT 'ACTIVE',
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    CONSTRAINT single_row_check CHECK (id = 1)
);
