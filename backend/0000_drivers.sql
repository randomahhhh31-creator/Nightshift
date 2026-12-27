CREATE TABLE drivers(id TEXT PRIMARY KEY, nick TEXT NOT NULL, laps TEXT NOT NULL, updated INTEGER NOT NULL);
--> statement-breakpoint
CREATE TABLE devices(id TEXT PRIMARY KEY, owner TEXT NOT NULL);
--> statement-breakpoint
CREATE INDEX device_owner ON devices(owner);
--> statement-breakpoint
CREATE TABLE pairs(hash TEXT PRIMARY KEY, owner TEXT NOT NULL UNIQUE, expires INTEGER NOT NULL);
--> statement-breakpoint
CREATE TABLE relations(src TEXT NOT NULL, dst TEXT NOT NULL, PRIMARY KEY(src,dst));
--> statement-breakpoint
CREATE INDEX recipients ON relations(dst);
--> statement-breakpoint
CREATE TABLE receipts(id TEXT PRIMARY KEY, expires INTEGER NOT NULL);
--> statement-breakpoint
CREATE INDEX receipt_expiry ON receipts(expires);
