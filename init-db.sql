-- Create tenant_data table
CREATE TABLE IF NOT EXISTS tenant_data (
    id SERIAL PRIMARY KEY,
    tier VARCHAR(20) NOT NULL,
    payload JSONB NOT NULL,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT CURRENT_TIMESTAMP
);

-- Create index on tier for faster queries
CREATE INDEX IF NOT EXISTS idx_tenant_data_tier ON tenant_data(tier);

-- Seed with initial data for each tier
INSERT INTO tenant_data (tier, payload) VALUES
('free', '{"message": "Free tier data point 1", "version": 1}'),
('free', '{"message": "Free tier data point 2", "version": 1}'),
('free', '{"message": "Free tier data point 3", "version": 1}'),
('pro', '{"message": "Pro tier data point 1", "version": 1}'),
('pro', '{"message": "Pro tier data point 2", "version": 1}'),
('pro', '{"message": "Pro tier data point 3", "version": 1}'),
('enterprise', '{"message": "Enterprise tier data point 1", "version": 1}'),
('enterprise', '{"message": "Enterprise tier data point 2", "version": 1}'),
('enterprise', '{"message": "Enterprise tier data point 3", "version": 1}');

-- Verify data was inserted
SELECT COUNT(*) as total_records, tier FROM tenant_data GROUP BY tier;
