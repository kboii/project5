-- project-auth: yerel (forum-dışı) hesaplar — arkadaşların forum kaydı olmadan
-- oyuna girebilmesi için geçici kayıt sistemi. Forum tabanlı verify.php akışı
-- DEĞİŞMEDİ; bu tablo yalnız TryLogin'in ÖNCE baktığı ek bir kaynak.
CREATE TABLE IF NOT EXISTS `project_local_accounts` (
    `id`            INT UNSIGNED NOT NULL AUTO_INCREMENT,
    `username`      VARCHAR(32)  NOT NULL,
    `salt`          VARCHAR(32)  NOT NULL,
    `password_hash` CHAR(64)     NOT NULL,
    `created_at`    DATETIME     NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uniq_username` (`username`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4;
