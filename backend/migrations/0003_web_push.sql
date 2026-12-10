CREATE TABLE push_subscriptions (
  id TEXT PRIMARY KEY,
  endpoint TEXT NOT NULL UNIQUE,
  p256dh TEXT NOT NULL,
  auth TEXT NOT NULL,
  expires_at INTEGER,
  created_at INTEGER NOT NULL
);
CREATE TABLE push_device_state (
  device_id TEXT PRIMARY KEY,
  status TEXT NOT NULL CHECK(status IN ('online','offline')),
  version INTEGER NOT NULL DEFAULT 0,
  checked_at INTEGER NOT NULL
);
CREATE TABLE push_deliveries (
  id INTEGER PRIMARY KEY,
  device_id TEXT NOT NULL,
  version INTEGER NOT NULL,
  subscription_id TEXT NOT NULL REFERENCES push_subscriptions(id) ON DELETE CASCADE,
  status TEXT NOT NULL,
  last_seen TEXT,
  created_at INTEGER NOT NULL,
  outcome TEXT NOT NULL DEFAULT 'pending',
  UNIQUE(device_id, version, subscription_id)
);
CREATE INDEX push_pending ON push_deliveries(outcome, id);
CREATE INDEX push_delivery_retention ON push_deliveries(created_at);
