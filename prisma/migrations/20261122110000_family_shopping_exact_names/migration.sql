-- Match JavaScript equality after NFKC and case normalization, including accents.
ALTER TABLE `FamilyShoppingItem` MODIFY `normalized` VARCHAR(120) CHARACTER SET utf8mb4 COLLATE utf8mb4_bin NOT NULL;
