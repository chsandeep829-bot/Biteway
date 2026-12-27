PRAGMA foreign_keys = ON;

-- Allow a rider to hold several orders while retaining a full offer/rejection history.
-- Only one active rider assignment may exist for an order at a time.
CREATE TABLE order_assignments_v4 (
  id TEXT PRIMARY KEY,
  order_id TEXT NOT NULL REFERENCES orders(id) ON DELETE CASCADE,
  delivery_partner_id TEXT NOT NULL REFERENCES users(id),
  assigned_by TEXT NOT NULL REFERENCES users(id),
  status TEXT NOT NULL DEFAULT 'assigned'
    CHECK (status IN ('assigned','accepted','picked_up','delivered','cancelled','rejected')),
  assigned_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now')),
  updated_at TEXT NOT NULL DEFAULT (strftime('%Y-%m-%dT%H:%M:%fZ','now'))
);

INSERT INTO order_assignments_v4
  (id,order_id,delivery_partner_id,assigned_by,status,assigned_at,updated_at)
SELECT id,order_id,delivery_partner_id,assigned_by,status,assigned_at,updated_at
FROM order_assignments;

DROP TABLE order_assignments;
ALTER TABLE order_assignments_v4 RENAME TO order_assignments;

CREATE UNIQUE INDEX idx_one_active_assignment_per_order
  ON order_assignments(order_id)
  WHERE status IN ('assigned','accepted','picked_up');

CREATE INDEX idx_assignment_partner_status
  ON order_assignments(delivery_partner_id,status,assigned_at);
CREATE INDEX idx_assignment_order_status
  ON order_assignments(order_id,status);
