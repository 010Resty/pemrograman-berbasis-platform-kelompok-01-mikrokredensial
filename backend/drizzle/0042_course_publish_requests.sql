CREATE TABLE `course_publish_requests` (
	`id` int AUTO_INCREMENT NOT NULL,
	`course_id` int NOT NULL,
	`requested_by` int,
	`note` varchar(500),
	`status` enum('pending','approved','rejected') NOT NULL DEFAULT 'pending',
	`decided_by` int,
	`decided_at` timestamp,
	`decided_note` varchar(500),
	`seen_at` timestamp,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	`updated_at` timestamp NOT NULL DEFAULT (now()) ON UPDATE now(),
	CONSTRAINT `course_publish_requests_id` PRIMARY KEY(`id`),
	CONSTRAINT `course_publish_requests_course_id_courses_id_fk` FOREIGN KEY (`course_id`) REFERENCES `courses`(`id`) ON DELETE cascade ON UPDATE cascade,
	CONSTRAINT `course_publish_requests_requested_by_users_id_fk` FOREIGN KEY (`requested_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE cascade,
	CONSTRAINT `course_publish_requests_decided_by_users_id_fk` FOREIGN KEY (`decided_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE cascade
);
--> statement-breakpoint
CREATE INDEX `course_publish_requests_status_idx` ON `course_publish_requests` (`status`);--> statement-breakpoint
CREATE INDEX `course_publish_requests_course_idx` ON `course_publish_requests` (`course_id`);--> statement-breakpoint
CREATE INDEX `course_publish_requests_by_idx` ON `course_publish_requests` (`requested_by`);
