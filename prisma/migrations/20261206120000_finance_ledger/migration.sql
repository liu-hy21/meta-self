-- CreateTable
CREATE TABLE `FinanceLedgerBook` (
    `userId` VARCHAR(191) NOT NULL,
    `revision` INTEGER NOT NULL DEFAULT 0,
    `salaryOpeningMinor` BIGINT NOT NULL DEFAULT 0,
    `savingsOpeningMinor` BIGINT NOT NULL DEFAULT 0,

    PRIMARY KEY (`userId`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- CreateTable
CREATE TABLE `FinanceLedgerEntry` (
    `userId` VARCHAR(191) NOT NULL,
    `id` CHAR(36) NOT NULL,
    `type` ENUM('INCOME', 'EXPENSE', 'TRANSFER') NOT NULL,
    `amountMinor` BIGINT NOT NULL,
    `category` ENUM('LIVING', 'FOOD', 'SHOPPING', 'CLOTHING') NULL,
    `isSalary` BOOLEAN NOT NULL DEFAULT false,
    `refundOf` CHAR(36) NULL,
    `day` CHAR(10) NOT NULL,
    `remark` VARCHAR(240) NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updatedAt` DATETIME(3) NOT NULL,

    INDEX `FinanceLedgerEntry_userId_day_idx`(`userId`, `day`),
    PRIMARY KEY (`userId`, `id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

-- AddForeignKey
ALTER TABLE `FinanceLedgerBook` ADD CONSTRAINT `FinanceLedgerBook_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

-- AddForeignKey
ALTER TABLE `FinanceLedgerEntry` ADD CONSTRAINT `FinanceLedgerEntry_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `FinanceLedgerBook`(`userId`) ON DELETE CASCADE ON UPDATE CASCADE;

