-- x_faction Faz 3 - Bölge onay akışı + hood haraç göstergesi
-- Tekrar çalıştırılabilir. income_display: yalnız GÖSTERGE (spec kararı —
-- otomatik para hareketi YOK, ileride ayrı bir sistem yazılacak).

SET @col_exists = (
  SELECT COUNT(*) FROM INFORMATION_SCHEMA.COLUMNS
  WHERE TABLE_SCHEMA = DATABASE() AND TABLE_NAME = 'faction_territories' AND COLUMN_NAME = 'income_display'
);
SET @sql = IF(@col_exists = 0,
  'ALTER TABLE `faction_territories` ADD COLUMN `income_display` int NOT NULL DEFAULT 0 AFTER `visibility`',
  'SELECT 1');
PREPARE stmt FROM @sql; EXECUTE stmt; DEALLOCATE PREPARE stmt;
