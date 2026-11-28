CREATE TABLE `AnnualPlan` (
 `id` VARCHAR(191) NOT NULL,
 `userId` VARCHAR(191) NOT NULL,
 `year` INTEGER NOT NULL,
 `content` JSON NOT NULL,
 `updatedAt` DATETIME(3) NOT NULL,
 UNIQUE INDEX `AnnualPlan_userId_year_key` (`userId`, `year`),
 PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
ALTER TABLE `AnnualPlan` ADD CONSTRAINT `AnnualPlan_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
