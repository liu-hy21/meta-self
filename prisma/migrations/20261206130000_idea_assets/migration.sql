CREATE TABLE `IdeaAsset` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `text` TEXT NOT NULL,
    `mime` VARCHAR(16) NOT NULL,
    `sizeBytes` INTEGER NOT NULL,
    `sha256` CHAR(64) NOT NULL,
    `image` MEDIUMBLOB NOT NULL,
    `createdAt` DATETIME(3) NOT NULL,

    INDEX `IdeaAsset_userId_createdAt_idx`(`userId`, `createdAt`),
    PRIMARY KEY (`userId`, `id`),
    CONSTRAINT `IdeaAsset_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
