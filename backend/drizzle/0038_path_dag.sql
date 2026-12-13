CREATE TABLE `learning_paths` (
	`id` int AUTO_INCREMENT NOT NULL,
	`slug` varchar(100) NOT NULL,
	`title` varchar(200) NOT NULL,
	`description` text,
	`cover_image` varchar(500),
	`status` enum('draft','published','archived') NOT NULL DEFAULT 'draft',
	`version` int NOT NULL DEFAULT 1,
	`created_by` int,
	`published_at` timestamp,
	`archived_at` timestamp,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	`updated_at` timestamp NOT NULL DEFAULT (now()) ON UPDATE CURRENT_TIMESTAMP,
	CONSTRAINT `learning_paths_id` PRIMARY KEY(`id`),
	CONSTRAINT `learning_paths_slug_unique` UNIQUE(`slug`)
);
--> statement-breakpoint
CREATE TABLE `learning_path_nodes` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`course_id` int NOT NULL,
	`node_key` varchar(64) NOT NULL,
	`is_start` boolean NOT NULL DEFAULT false,
	`is_required` boolean NOT NULL DEFAULT true,
	`position` int NOT NULL DEFAULT 0,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `learning_path_nodes_id` PRIMARY KEY(`id`),
	CONSTRAINT `learning_path_nodes_path_course_key_uniq` UNIQUE(`path_id`,`course_id`,`node_key`)
);
--> statement-breakpoint
CREATE TABLE `learning_path_branch_groups` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`key` varchar(64) NOT NULL,
	`title` varchar(200) NOT NULL,
	`description` text,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `learning_path_branch_groups_id` PRIMARY KEY(`id`),
	CONSTRAINT `learning_path_branch_groups_path_key_uniq` UNIQUE(`path_id`,`key`)
);
--> statement-breakpoint
CREATE TABLE `learning_path_branch_options` (
	`id` int AUTO_INCREMENT NOT NULL,
	`group_id` int NOT NULL,
	`from_node_id` int NOT NULL,
	`entry_node_id` int NOT NULL,
	`title` varchar(200) NOT NULL,
	`position` int NOT NULL DEFAULT 0,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `learning_path_branch_options_id` PRIMARY KEY(`id`),
	CONSTRAINT `learning_path_branch_options_group_entry_uniq` UNIQUE(`group_id`,`entry_node_id`)
);
--> statement-breakpoint
CREATE TABLE `learning_path_edges` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`from_node_id` int NOT NULL,
	`to_node_id` int NOT NULL,
	`kind` enum('requires','branch','converge') NOT NULL DEFAULT 'requires',
	`dependency` enum('ALL','ANY') NOT NULL DEFAULT 'ALL',
	`branch_group_id` int,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `learning_path_edges_id` PRIMARY KEY(`id`),
	CONSTRAINT `learning_path_edges_path_from_to_uniq` UNIQUE(`path_id`,`from_node_id`,`to_node_id`)
);
--> statement-breakpoint
CREATE TABLE `learning_path_teachers` (
	`path_id` int NOT NULL,
	`user_id` int NOT NULL,
	`assigned_by` int,
	`assigned_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `learning_path_teachers_pk` PRIMARY KEY(`path_id`,`user_id`)
);
--> statement-breakpoint
CREATE TABLE `path_enrollments` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_id` int NOT NULL,
	`user_id` int NOT NULL,
	`status` enum('active','completed','cancelled') NOT NULL DEFAULT 'active',
	`enrolled_at` timestamp NOT NULL DEFAULT (now()),
	`completed_at` timestamp,
	CONSTRAINT `path_enrollments_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_enrollments_path_user_uniq` UNIQUE(`path_id`,`user_id`)
);
--> statement-breakpoint
CREATE TABLE `path_branch_selections` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_enrollment_id` int NOT NULL,
	`group_id` int NOT NULL,
	`option_id` int NOT NULL,
	`status` enum('active','left') NOT NULL DEFAULT 'active',
	`selected_at` timestamp NOT NULL DEFAULT (now()),
	`left_at` timestamp,
	CONSTRAINT `path_branch_selections_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_branch_selections_enrollment_option_uniq` UNIQUE(`path_enrollment_id`,`option_id`)
);
--> statement-breakpoint
CREATE TABLE `path_branch_history` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_enrollment_id` int NOT NULL,
	`group_id` int,
	`option_id` int,
	`action` enum('selected','left','reselected') NOT NULL,
	`actor_user_id` int,
	`created_at` timestamp NOT NULL DEFAULT (now()),
	CONSTRAINT `path_branch_history_id` PRIMARY KEY(`id`)
);
--> statement-breakpoint
CREATE TABLE `path_course_progress` (
	`id` int AUTO_INCREMENT NOT NULL,
	`path_enrollment_id` int NOT NULL,
	`course_id` int NOT NULL,
	`node_id` int,
	`status` enum('locked','available','in_progress','completed') NOT NULL DEFAULT 'locked',
	`progress_percent` int NOT NULL DEFAULT 0,
	`completed_at` timestamp,
	`updated_at` timestamp NOT NULL DEFAULT (now()) ON UPDATE CURRENT_TIMESTAMP,
	CONSTRAINT `path_course_progress_id` PRIMARY KEY(`id`),
	CONSTRAINT `path_course_progress_enrollment_course_node_uniq` UNIQUE(`path_enrollment_id`,`course_id`,`node_id`)
);
--> statement-breakpoint
CREATE INDEX `learning_paths_status_idx` ON `learning_paths` (`status`);--> statement-breakpoint
CREATE INDEX `learning_paths_status_published_idx` ON `learning_paths` (`status`,`published_at`);--> statement-breakpoint
CREATE INDEX `learning_path_nodes_path_idx` ON `learning_path_nodes` (`path_id`);--> statement-breakpoint
CREATE INDEX `learning_path_nodes_course_idx` ON `learning_path_nodes` (`course_id`);--> statement-breakpoint
CREATE INDEX `learning_path_edges_path_from_idx` ON `learning_path_edges` (`path_id`,`from_node_id`);--> statement-breakpoint
CREATE INDEX `learning_path_edges_to_idx` ON `learning_path_edges` (`to_node_id`);--> statement-breakpoint
CREATE INDEX `learning_path_branch_groups_path_idx` ON `learning_path_branch_groups` (`path_id`);--> statement-breakpoint
CREATE INDEX `learning_path_branch_options_group_idx` ON `learning_path_branch_options` (`group_id`);--> statement-breakpoint
CREATE INDEX `learning_path_branch_options_from_idx` ON `learning_path_branch_options` (`from_node_id`);--> statement-breakpoint
CREATE INDEX `learning_path_teachers_user_idx` ON `learning_path_teachers` (`user_id`);--> statement-breakpoint
CREATE INDEX `path_enrollments_user_status_idx` ON `path_enrollments` (`user_id`,`status`);--> statement-breakpoint
CREATE INDEX `path_enrollments_path_status_idx` ON `path_enrollments` (`path_id`,`status`);--> statement-breakpoint
CREATE INDEX `path_branch_selections_enrollment_status_idx` ON `path_branch_selections` (`path_enrollment_id`,`status`);--> statement-breakpoint
CREATE INDEX `path_course_progress_enrollment_status_idx` ON `path_course_progress` (`path_enrollment_id`,`status`);--> statement-breakpoint
ALTER TABLE `learning_path_nodes` ADD CONSTRAINT `learning_path_nodes_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_nodes` ADD CONSTRAINT `learning_path_nodes_course_id_courses_id_fk` FOREIGN KEY (`course_id`) REFERENCES `courses`(`id`) ON DELETE restrict ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_branch_groups` ADD CONSTRAINT `learning_path_branch_groups_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_branch_options` ADD CONSTRAINT `learning_path_branch_options_group_id_branch_groups_id_fk` FOREIGN KEY (`group_id`) REFERENCES `learning_path_branch_groups`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_branch_options` ADD CONSTRAINT `learning_path_branch_options_from_node_id_nodes_id_fk` FOREIGN KEY (`from_node_id`) REFERENCES `learning_path_nodes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_branch_options` ADD CONSTRAINT `learning_path_branch_options_entry_node_id_nodes_id_fk` FOREIGN KEY (`entry_node_id`) REFERENCES `learning_path_nodes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_edges` ADD CONSTRAINT `learning_path_edges_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_edges` ADD CONSTRAINT `learning_path_edges_from_node_id_nodes_id_fk` FOREIGN KEY (`from_node_id`) REFERENCES `learning_path_nodes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_edges` ADD CONSTRAINT `learning_path_edges_to_node_id_nodes_id_fk` FOREIGN KEY (`to_node_id`) REFERENCES `learning_path_nodes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_edges` ADD CONSTRAINT `learning_path_edges_branch_group_id_branch_groups_id_fk` FOREIGN KEY (`branch_group_id`) REFERENCES `learning_path_branch_groups`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_teachers` ADD CONSTRAINT `learning_path_teachers_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_teachers` ADD CONSTRAINT `learning_path_teachers_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_path_teachers` ADD CONSTRAINT `learning_path_teachers_assigned_by_users_id_fk` FOREIGN KEY (`assigned_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `learning_paths` ADD CONSTRAINT `learning_paths_created_by_users_id_fk` FOREIGN KEY (`created_by`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_enrollments` ADD CONSTRAINT `path_enrollments_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_enrollments` ADD CONSTRAINT `path_enrollments_user_id_users_id_fk` FOREIGN KEY (`user_id`) REFERENCES `users`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_selections` ADD CONSTRAINT `path_branch_selections_enrollment_id_enrollments_id_fk` FOREIGN KEY (`path_enrollment_id`) REFERENCES `path_enrollments`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_selections` ADD CONSTRAINT `path_branch_selections_group_id_branch_groups_id_fk` FOREIGN KEY (`group_id`) REFERENCES `learning_path_branch_groups`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_selections` ADD CONSTRAINT `path_branch_selections_option_id_branch_options_id_fk` FOREIGN KEY (`option_id`) REFERENCES `learning_path_branch_options`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_history` ADD CONSTRAINT `path_branch_history_enrollment_id_enrollments_id_fk` FOREIGN KEY (`path_enrollment_id`) REFERENCES `path_enrollments`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_history` ADD CONSTRAINT `path_branch_history_group_id_branch_groups_id_fk` FOREIGN KEY (`group_id`) REFERENCES `learning_path_branch_groups`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_history` ADD CONSTRAINT `path_branch_history_option_id_branch_options_id_fk` FOREIGN KEY (`option_id`) REFERENCES `learning_path_branch_options`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_branch_history` ADD CONSTRAINT `path_branch_history_actor_users_id_fk` FOREIGN KEY (`actor_user_id`) REFERENCES `users`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_course_progress` ADD CONSTRAINT `path_course_progress_enrollment_id_enrollments_id_fk` FOREIGN KEY (`path_enrollment_id`) REFERENCES `path_enrollments`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_course_progress` ADD CONSTRAINT `path_course_progress_course_id_courses_id_fk` FOREIGN KEY (`course_id`) REFERENCES `courses`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `path_course_progress` ADD CONSTRAINT `path_course_progress_node_id_nodes_id_fk` FOREIGN KEY (`node_id`) REFERENCES `learning_path_nodes`(`id`) ON DELETE cascade ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `certificates` ADD `path_enrollment_id` int NULL;--> statement-breakpoint
CREATE INDEX `certificates_path_enrollment_idx` ON `certificates` (`path_enrollment_id`);--> statement-breakpoint
CREATE UNIQUE INDEX `certificates_user_course_path_uniq` ON `certificates` (`user_id`,`course_id`,`path_enrollment_id`);--> statement-breakpoint
ALTER TABLE `certificates` ADD CONSTRAINT `certificates_path_enrollment_id_path_enrollments_id_fk` FOREIGN KEY (`path_enrollment_id`) REFERENCES `path_enrollments`(`id`) ON DELETE cascade ON UPDATE cascade;
