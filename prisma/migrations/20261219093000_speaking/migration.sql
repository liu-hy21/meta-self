-- CreateTable
CREATE TABLE `SpeakingMaterial` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `level` CHAR(2) NOT NULL,
    `text` TEXT NOT NULL,
    `replaces` CHAR(36) NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    INDEX `SpeakingMaterial_userId_level_createdAt_idx`(`userId`, `level`, `createdAt`),
    PRIMARY KEY (`userId`, `id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `SpeakingSession` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `mode` VARCHAR(20) NOT NULL,
    `level` CHAR(2) NOT NULL,
    `skill` VARCHAR(40) NOT NULL,
    `scenario` JSON NOT NULL,
    `revision` INTEGER NOT NULL DEFAULT 0,
    `status` VARCHAR(20) NOT NULL DEFAULT 'active',
    `coverage` VARCHAR(20) NULL,
    `startedAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `endedAt` DATETIME(3) NULL,

    INDEX `SpeakingSession_userId_startedAt_idx`(`userId`, `startedAt`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `SpeakingTurn` (
    `sessionId` CHAR(36) NOT NULL,
    `seq` INTEGER NOT NULL,
    `speaker` VARCHAR(16) NOT NULL,
    `text` TEXT NOT NULL,
    `hint` VARCHAR(16) NOT NULL,
    `retryOf` INTEGER NULL,

    PRIMARY KEY (`sessionId`, `seq`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `SpeakingAssessment` (
    `sessionId` CHAR(36) NOT NULL,
    `version` INTEGER NOT NULL,
    `feedback` JSON NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    PRIMARY KEY (`sessionId`, `version`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `SpeakingOperation` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `digest` CHAR(64) NOT NULL,
    `receipt` JSON NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),

    PRIMARY KEY (`userId`, `id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `SpeakingMaterial` ADD CONSTRAINT `SpeakingMaterial_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `SpeakingSession` ADD CONSTRAINT `SpeakingSession_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `SpeakingTurn` ADD CONSTRAINT `SpeakingTurn_sessionId_fkey` FOREIGN KEY (`sessionId`) REFERENCES `SpeakingSession`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `SpeakingAssessment` ADD CONSTRAINT `SpeakingAssessment_sessionId_fkey` FOREIGN KEY (`sessionId`) REFERENCES `SpeakingSession`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `SpeakingOperation` ADD CONSTRAINT `SpeakingOperation_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

