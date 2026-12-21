CREATE TABLE `rate_limit_counters` (
	`bucket_key` char(64) NOT NULL,
	`window_start` bigint NOT NULL,
	`prev_count` int NOT NULL DEFAULT 0,
	`curr_count` int NOT NULL DEFAULT 0,
	`tokens` double NOT NULL DEFAULT 0,
	`last_refill` bigint NOT NULL,
	`updated_at` timestamp NOT NULL DEFAULT (now()) ON UPDATE now(),
	CONSTRAINT `rate_limit_counters_bucket_key` PRIMARY KEY(`bucket_key`)
);
--> statement-breakpoint
CREATE INDEX `rate_limit_counters_window_idx` ON `rate_limit_counters` (`window_start`);
