CREATE TABLE `BodyReimbursement` (
    `id` CHAR(36) NOT NULL,
    `userId` VARCHAR(191) NOT NULL,
    `day` DATE NOT NULL,
    `fingerprint` CHAR(64) NOT NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    INDEX `BodyReimbursement_userId_day_createdAt_idx`(`userId`, `day`, `createdAt`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE `BodyReimbursementImage` (
    `id` VARCHAR(64) NOT NULL,
    `reimbursementId` CHAR(36) NOT NULL,
    `kind` ENUM('INVOICE', 'MEDICAL_RECORD', 'EXPENSE_LIST') NOT NULL,
    `position` INTEGER NOT NULL,
    `storedName` VARCHAR(191) NOT NULL,
    `mime` VARCHAR(191) NOT NULL,
    `sizeBytes` INTEGER NOT NULL,
    `sha256` CHAR(64) NOT NULL,
    UNIQUE INDEX `BodyReimbursementImage_reimbursementId_position_key`(`reimbursementId`, `position`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

ALTER TABLE `BodyReimbursement` ADD CONSTRAINT `BodyReimbursement_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
ALTER TABLE `BodyReimbursementImage` ADD CONSTRAINT `BodyReimbursementImage_reimbursementId_fkey` FOREIGN KEY (`reimbursementId`) REFERENCES `BodyReimbursement`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
