CREATE TABLE `FinanceQqqPlan` (
    `id` VARCHAR(191) NOT NULL,
    `userId` VARCHAR(191) NOT NULL,
    `highPriceUsd` DOUBLE NOT NULL,
    `firstDrawdownPct` DOUBLE NOT NULL,
    `fifthDrawdownPct` DOUBLE NOT NULL,
    `cashWan` DOUBLE NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updatedAt` DATETIME(3) NOT NULL,

    UNIQUE INDEX `FinanceQqqPlan_userId_key`(`userId`),
    INDEX `FinanceQqqPlan_userId_updatedAt_idx`(`userId`, `updatedAt`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

ALTER TABLE `FinanceQqqPlan`
    ADD CONSTRAINT `FinanceQqqPlan_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
