-- Hapus konsep sub-modul: hierarki kini modul -> materi langsung.
-- 1) Rank semua materi per modul: urut sub.position (materi ber-sub lebih
--    dulu, sama seperti tampilan lama), lalu position materi, lalu id.
--    Materi flat (sub_module_id NULL) menempati urutan setelah materi ber-sub.
CREATE TABLE `_flatten_rank` (
	`id` int NOT NULL,
	`rn` int NOT NULL,
	CONSTRAINT `_flatten_rank_id` PRIMARY KEY(`id`)
);
--> statement-breakpoint
INSERT INTO `_flatten_rank` (`id`, `rn`)
SELECT mt.`id`, ROW_NUMBER() OVER (
	PARTITION BY mt.`module_id`
	ORDER BY COALESCE(s.`position`, 999999), mt.`position`, mt.`id`
) - 1
FROM `materials` mt
LEFT JOIN `sub_modules` s ON mt.`sub_module_id` = s.`id`;
--> statement-breakpoint
UPDATE `materials` m
JOIN `_flatten_rank` r ON r.`id` = m.`id`
SET m.`position` = r.`rn`;
--> statement-breakpoint
DROP TABLE `_flatten_rank`;
--> statement-breakpoint
ALTER TABLE `materials` DROP FOREIGN KEY `materials_sub_module_id_sub_modules_id_fk`;
--> statement-breakpoint
ALTER TABLE `materials` DROP INDEX `materials_submodule_idx`;
--> statement-breakpoint
ALTER TABLE `materials` DROP COLUMN `sub_module_id`;
--> statement-breakpoint
DROP TABLE `sub_modules`;
