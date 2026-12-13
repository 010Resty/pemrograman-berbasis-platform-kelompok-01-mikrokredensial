ALTER TABLE `learning_paths` ADD `builder_mode` enum('legacy','staged') NOT NULL DEFAULT 'legacy';--> statement-breakpoint
CREATE TABLE `path_stages` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`kind` enum('wajib','pilihan') NOT NULL,
	`title` varchar(200) NOT NULL,
	`position` int NOT NULL DEFAULT 0,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `path_stages_id` PRIMARY KEY(`id`)
);
--> statement-breakpoint
CREATE TABLE `path_stage_lanes` (
	`id` int AUTO_INCREMENT NOT NULL,
	`stage_id` int NOT NULL,
	`title` varchar(200) NOT NULL,
	`position` int NOT NULL DEFAULT 0,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `path_stage_lanes_id` PRIMARY KEY(`id`)
);
--> statement-breakpoint
CREATE TABLE `path_stage_courses` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`stage_id` int NOT NULL,
	`lane_id` int,
	`course_id` int NOT NULL,
	`position` int NOT NULL DEFAULT 0,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `path_stage_courses_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_stage_courses_path_course_uniq` UNIQUE(`path_id`,`course_id`)
);
--> statement-breakpoint
CREATE TABLE `path_lane_selections` (
	`id` int AUTO_INCREMENT NOT NULL,
	`user_id` int NOT NULL,
	`stage_id` int NOT NULL,
	`lane_id` int NOT NULL,
	`status` enum('active','left') NOT NULL DEFAULT 'active',
	`selected_at` timestamp NOT NULL DEFAULT (now()),
	`left_at` timestamp,
	CONSTRAINT `path_lane_selections_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_lane_selections_user_stage_lane_uniq` UNIQUE(`user_id`,`stage_id`,`lane_id`)
);
--> statement-breakpoint
CREATE TABLE `path_stage_completions` (
	`id` int AUTO_INCREMENT NOT NULL,
	`user_id` int NOT NULL,
	`stage_id` int NOT NULL,
	`completed_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `path_stage_completions_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_stage_completions_user_stage_uniq` UNIQUE(`user_id`,`stage_id`)
);
--> statement-breakpoint
CREATE INDEX `path_stages_path_idx` ON `path_stages` (`path_id`);--> statement-breakpoint
CREATE INDEX `path_stages_path_position_idx` ON `path_stages` (`path_id`,`position`);--> statement-breakpoint
CREATE INDEX `path_stage_lanes_stage_idx` ON `path_stage_lanes` (`stage_id`);--> statement-breakpoint
CREATE INDEX `path_stage_lanes_stage_position_idx` ON `path_stage_lanes` (`stage_id`,`position`);--> statement-breakpoint
CREATE INDEX `path_stage_courses_stage_idx` ON `path_stage_courses` (`stage_id`);--> statement-breakpoint
CREATE INDEX `path_stage_courses_lane_idx` ON `path_stage_courses` (`lane_id`);--> statement-breakpoint
CREATE INDEX `path_stage_courses_course_idx` ON `path_stage_courses` (`course_id`);--> statement-breakpoint
CREATE INDEX `path_lane_selections_user_stage_status_idx` ON `path_lane_selections` (`user_id`,`stage_id`,`status`);--> statement-breakpoint
CREATE INDEX `path_stage_completions_user_idx` ON `path_stage_completions` (`user_id`);--> statement-breakpoint
ALTER TABLE `path_stages` ADD CONSTRAINT `path_stages_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_lanes` ADD CONSTRAINT `path_stage_lanes_stage_id_path_stages_id_fk` FOREIGN KEY (`stage_id`) REFERENCES `path_stages`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_courses` ADD CONSTRAINT `path_stage_courses_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_courses` ADD CONSTRAINT `path_stage_courses_stage_id_path_stages_id_fk` FOREIGN KEY (`stage_id`) REFERENCES `path_stages`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_courses` ADD CONSTRAINT `path_stage_courses_lane_id_path_stage_lanes_id_fk` FOREIGN KEY (`lane_id`) REFERENCES `path_stage_lanes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_courses` ADD CONSTRAINT `path_stage_courses_course_id_courses_id_fk` FOREIGN KEY (`course_id`) REFERENCES `courses`(`id`) ON DELETE restrict ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_lane_selections` ADD CONSTRAINT `path_lane_selections_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_lane_selections` ADD CONSTRAINT `path_lane_selections_stage_id_path_stages_id_fk` FOREIGN KEY (`stage_id`) REFERENCES `path_stages`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_lane_selections` ADD CONSTRAINT `path_lane_selections_lane_id_path_stage_lanes_id_fk` FOREIGN KEY (`lane_id`) REFERENCES `path_stage_lanes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_completions` ADD CONSTRAINT `path_stage_completions_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_stage_completions` ADD CONSTRAINT `path_stage_completions_stage_id_path_stages_id_fk` FOREIGN KEY (`stage_id`) REFERENCES `path_stages`(`id`) ON DELETE cascade ON UPDATE cascade;
