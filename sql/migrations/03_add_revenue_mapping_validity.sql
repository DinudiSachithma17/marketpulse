-- Add reporting period restrictions to revenue mapping rules

ALTER TABLE config.revenue_mapping
ADD COLUMN IF NOT EXISTS valid_from DATE,
ADD COLUMN IF NOT EXISTS valid_to DATE;

-- Ensure that the validity range is logically correct

ALTER TABLE config.revenue_mapping
ADD CONSTRAINT chk_revenue_mapping_validity
CHECK (
    valid_from IS NULL
    OR valid_to IS NULL
    OR valid_from <= valid_to
);