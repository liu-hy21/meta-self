ALTER TABLE `RelationPhoto`
  ADD COLUMN `clientOperationId` VARCHAR(36) NULL,
  ADD UNIQUE INDEX `RelationPhoto_personId_clientOperationId_key` (`personId`, `clientOperationId`);
