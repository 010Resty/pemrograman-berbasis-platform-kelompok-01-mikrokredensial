ALTER TABLE `learning_paths` ADD `price_label` varchar(100) NOT NULL DEFAULT 'GRATIS';--> statement-breakpoint
ALTER TABLE `learning_paths` ADD `price_nominal` int NOT NULL DEFAULT 0;--> statement-breakpoint
ALTER TABLE `payments` MODIFY `course_id` int NULL;--> statement-breakpoint
ALTER TABLE `payments` ADD `path_id` int NULL;--> statement-breakpoint
CREATE INDEX `payments_path_idx` ON `payments` (`path_id`);--> statement-breakpoint
ALTER TABLE `payments` ADD CONSTRAINT `payments_path_id_learning_paths_id_fk` FOREIGN KEY (`path_id`) REFERENCES `learning_paths`(`id`) ON DELETE set null ON UPDATE cascade;--> statement-breakpoint
ALTER TABLE `revenue_ledger` ADD UNIQUE INDEX `revenue_ledger_payment_course_uniq` (`payment_id`,`course_id`);--> statement-breakpoint
ALTER TABLE `revenue_ledger` DROP INDEX `revenue_ledger_payment_id_unique`;
