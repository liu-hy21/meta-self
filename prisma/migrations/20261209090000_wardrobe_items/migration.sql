CREATE TABLE `WardrobeItem` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `category` VARCHAR(16) NOT NULL,
    `name` VARCHAR(60) NULL,
    `mime` VARCHAR(16) NOT NULL,
    `sizeBytes` INTEGER NOT NULL,
    `sha256` CHAR(64) NOT NULL,
    `image` MEDIUMBLOB NOT NULL,
    `createdAt` DATETIME(3) NOT NULL,

    INDEX `WardrobeItem_userId_createdAt_idx`(`userId`, `createdAt`),
    PRIMARY KEY (`userId`, `id`),
    CONSTRAINT `WardrobeItem_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
