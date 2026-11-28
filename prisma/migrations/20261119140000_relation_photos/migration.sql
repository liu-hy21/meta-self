CREATE TABLE `RelationPhoto` (
  `id` VARCHAR(191) NOT NULL,
  `personId` VARCHAR(191) NOT NULL,
  `storedName` VARCHAR(191) NOT NULL,
  `mime` VARCHAR(191) NOT NULL,
  `caption` VARCHAR(160) NOT NULL DEFAULT '',
  `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
  UNIQUE INDEX `RelationPhoto_storedName_key` (`storedName`),
  INDEX `RelationPhoto_personId_createdAt_idx` (`personId`, `createdAt`),
  PRIMARY KEY (`id`),
  CONSTRAINT `RelationPhoto_personId_fkey` FOREIGN KEY (`personId`) REFERENCES `RelationPerson` (`id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
