UPDATE `FinanceQqqPlan`
SET `cashWan` = `cashWan` * 10000;

ALTER TABLE `FinanceQqqPlan`
    CHANGE COLUMN `cashWan` `cashUsd` DOUBLE NOT NULL;
