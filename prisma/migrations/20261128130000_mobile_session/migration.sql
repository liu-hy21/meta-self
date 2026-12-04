CREATE TABLE `MobileSession` (
    `id` VARCHAR(191) NOT NULL,
    `userId` VARCHAR(191) NOT NULL,
    `accessTokenHash` CHAR(64) NOT NULL,
    `refreshTokenHash` CHAR(64) NOT NULL,
    `accessExpiresAt` DATETIME(3) NOT NULL,
    `refreshExpiresAt` DATETIME(3) NOT NULL,

    UNIQUE INDEX `MobileSession_accessTokenHash_key`(`accessTokenHash`),
    UNIQUE INDEX `MobileSession_refreshTokenHash_key`(`refreshTokenHash`),
    INDEX `MobileSession_userId_idx`(`userId`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

ALTER TABLE `MobileSession` ADD CONSTRAINT `MobileSession_userId_fkey`
    FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
