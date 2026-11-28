CREATE TABLE `FamilyLazyPlan` (
    `id` VARCHAR(191) NOT NULL,
    `userId` VARCHAR(191) NOT NULL,
    `seedKey` VARCHAR(191) NULL,
    `category` VARCHAR(20) NOT NULL,
    `name` VARCHAR(80) NOT NULL,
    `materials` TEXT NULL,
    `steps` TEXT NULL,
    `dishId` VARCHAR(191) NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updatedAt` DATETIME(3) NOT NULL,

    UNIQUE INDEX `FamilyLazyPlan_dishId_key`(`dishId`),
    INDEX `FamilyLazyPlan_userId_createdAt_idx`(`userId`, `createdAt`),
    UNIQUE INDEX `FamilyLazyPlan_userId_seedKey_key`(`userId`, `seedKey`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

CREATE TABLE `FamilyShoppingItem` (
    `id` VARCHAR(191) NOT NULL,
    `userId` VARCHAR(191) NOT NULL,
    `name` VARCHAR(120) NOT NULL,
    `normalized` VARCHAR(120) NOT NULL,
    `completedAt` DATETIME(3) NULL,
    `createdAt` DATETIME(3) NOT NULL DEFAULT CURRENT_TIMESTAMP(3),
    `updatedAt` DATETIME(3) NOT NULL,

    INDEX `FamilyShoppingItem_userId_completedAt_idx`(`userId`, `completedAt`),
    UNIQUE INDEX `FamilyShoppingItem_userId_normalized_key`(`userId`, `normalized`),
    PRIMARY KEY (`id`)
) DEFAULT CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;

ALTER TABLE `FamilyLazyPlan` ADD CONSTRAINT `FamilyLazyPlan_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;

ALTER TABLE `FamilyLazyPlan` ADD CONSTRAINT `FamilyLazyPlan_dishId_fkey` FOREIGN KEY (`dishId`) REFERENCES `KitchenDish`(`id`) ON DELETE SET NULL ON UPDATE CASCADE;

ALTER TABLE `FamilyShoppingItem` ADD CONSTRAINT `FamilyShoppingItem_userId_fkey` FOREIGN KEY (`userId`) REFERENCES `User`(`id`) ON DELETE CASCADE ON UPDATE CASCADE;
