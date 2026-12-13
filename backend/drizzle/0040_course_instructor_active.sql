ALTER TABLE `course_instructors` ADD `is_active` boolean NOT NULL DEFAULT true;--> statement-breakpoint
CREATE INDEX `course_instructors_active_idx` ON `course_instructors` (`course_id`,`is_active`);
