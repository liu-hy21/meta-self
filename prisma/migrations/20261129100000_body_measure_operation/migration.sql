ALTER TABLE `BodyMeasureLog`
  ADD COLUMN `clientOperationId` VARCHAR(36) NULL,
  ADD UNIQUE INDEX `BodyMeasureLog_userId_clientOperationId_key` (`userId`, `clientOperationId`);
