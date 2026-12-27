CREATE TABLE pilots(id TEXT PRIMARY KEY, nick TEXT NOT NULL, best INTEGER NOT NULL, seen INTEGER NOT NULL);
--> statement-breakpoint
CREATE INDEX pilots_seen ON pilots(seen);
