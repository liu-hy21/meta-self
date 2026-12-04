ALTER TABLE `AnnualPlan`
    ADD COLUMN `version` INTEGER NOT NULL DEFAULT 1,
    ADD COLUMN `updatedBy` VARCHAR(191) NULL;

UPDATE `AnnualPlan` SET `updatedBy` = `userId`;

ALTER TABLE `AnnualPlan` MODIFY `updatedBy` VARCHAR(191) NOT NULL;
