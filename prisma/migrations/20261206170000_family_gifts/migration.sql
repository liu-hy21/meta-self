CREATE TABLE `FamilyGift` (
  `id` VARCHAR(191) NOT NULL,
  `userId` VARCHAR(191) NOT NULL,
  `recipient` ENUM('ELDERS', 'PARTNER') NOT NULL,
  `name` VARCHAR(120) NOT NULL,
  `occasion` VARCHAR(80) NULL,
  `note` TEXT NULL,
  `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  PRIMARY KEY (`id`),
  INDEX `FamilyGift_userId_createdAt_idx` (`userId`, `createdAt`),
  CONSTRAINT `FamilyGift_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
