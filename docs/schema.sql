-- Reference DDL v1. One database per profile. IDs are opaque strings.
PRAGMA foreign_keys=ON;
BEGIN;
CREATE TABLE campaign(
 id TEXT PRIMARY KEY NOT NULL, title TEXT NOT NULL, state TEXT NOT NULL,
 strategy TEXT NOT NULL, placements_json TEXT NOT NULL, week_kop INTEGER,
 week_start TEXT, left_kop INTEGER, coverage_pct TEXT, observed_utc TEXT NOT NULL,
 revision TEXT NOT NULL, active_record INTEGER NOT NULL DEFAULT 1
);
CREATE TABLE product(sku TEXT PRIMARY KEY NOT NULL, offer_id TEXT, product_id TEXT, title TEXT, image_url TEXT);
CREATE TABLE member(
 campaign TEXT REFERENCES campaign(id) NOT NULL, sku TEXT REFERENCES product(sku) NOT NULL,
 state TEXT NOT NULL, bid_kop INTEGER, competitive_kop INTEGER, revision TEXT NOT NULL,
 observed_utc TEXT NOT NULL, PRIMARY KEY(campaign,sku)
);
CREATE TABLE ad_day(
 day TEXT NOT NULL, campaign TEXT NOT NULL, sku TEXT NOT NULL,
 views INTEGER, clicks INTEGER, cart INTEGER, orders INTEGER, model_orders INTEGER,
 spend_kop INTEGER, sales_kop INTEGER, model_sales_kop INTEGER, raw_drr TEXT,
 source TEXT NOT NULL, observed_utc TEXT NOT NULL, PRIMARY KEY(day,campaign,sku),
 FOREIGN KEY(campaign,sku) REFERENCES member(campaign,sku)
);
CREATE INDEX ad_by_sku ON ad_day(sku,day);
CREATE TABLE seller_day(
 day TEXT NOT NULL, sku TEXT NOT NULL REFERENCES product(sku), units INTEGER, ordered_kop INTEGER,
 observed_utc TEXT NOT NULL, PRIMARY KEY(day,sku)
);
CREATE TABLE stock(
 observed_utc TEXT NOT NULL, sku TEXT NOT NULL REFERENCES product(sku),
 scheme TEXT NOT NULL CHECK(scheme IN ('FBO','FBS')), warehouse TEXT NOT NULL,
 available INTEGER, PRIMARY KEY(observed_utc,sku,scheme,warehouse)
);
CREATE TABLE bid_event(
 campaign TEXT NOT NULL, sku TEXT NOT NULL, observed_utc TEXT NOT NULL, bid_kop INTEGER,
 origin TEXT NOT NULL, PRIMARY KEY(campaign,sku,observed_utc),
 FOREIGN KEY(campaign,sku) REFERENCES member(campaign,sku)
);
CREATE TABLE sync_job(
 id TEXT PRIMARY KEY NOT NULL, source TEXT NOT NULL, scope TEXT NOT NULL, start_day TEXT NOT NULL,
 end_day TEXT NOT NULL, remote_id TEXT, state TEXT NOT NULL, next_utc TEXT, error_code TEXT
);
CREATE TABLE coverage(
 source TEXT NOT NULL, scope TEXT NOT NULL, day TEXT NOT NULL, observed_utc TEXT NOT NULL,
 state TEXT NOT NULL, PRIMARY KEY(source,scope,day)
);
CREATE TABLE batch(
 id TEXT PRIMARY KEY NOT NULL, action TEXT NOT NULL, created_utc TEXT NOT NULL,
 expires_utc TEXT NOT NULL, request_hash TEXT NOT NULL, idem_key TEXT UNIQUE, state TEXT NOT NULL
);
CREATE TABLE change_item(
 batch TEXT REFERENCES batch(id) NOT NULL, campaign TEXT NOT NULL, sku TEXT NOT NULL DEFAULT '',
 before_value TEXT NOT NULL, after_value TEXT NOT NULL, revision TEXT NOT NULL,
 state TEXT NOT NULL, error_code TEXT, PRIMARY KEY(batch,campaign,sku)
);
CREATE TABLE audit(
 seq INTEGER PRIMARY KEY, batch TEXT NOT NULL, campaign TEXT NOT NULL, sku TEXT NOT NULL,
 at_utc TEXT NOT NULL, state TEXT NOT NULL, observed_value TEXT, reason TEXT,
 FOREIGN KEY(batch,campaign,sku) REFERENCES change_item(batch,campaign,sku)
);
CREATE TABLE preference(name TEXT PRIMARY KEY NOT NULL, value_json TEXT NOT NULL);
PRAGMA user_version=1;
COMMIT;
