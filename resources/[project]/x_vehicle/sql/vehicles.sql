-- x_vehicle SQL schema (Lua kodu ile uyumlu)

CREATE TABLE IF NOT EXISTS `vehicle_registry` (
  `id`           int          NOT NULL AUTO_INCREMENT,
  `model`        varchar(60)  NOT NULL,
  `plate`        varchar(15)  NOT NULL,
  `vin`          varchar(30)  NOT NULL,
  `owner_type`   enum('character','faction','business','government','system') NOT NULL DEFAULT 'system',
  `owner_id`     varchar(50)  NOT NULL DEFAULT 'system',
  `state_json`   longtext     DEFAULT NULL,
  `mods_json`    longtext     DEFAULT NULL,
  `is_active`    tinyint(1)   NOT NULL DEFAULT 1,
  `is_impounded` tinyint(1)   NOT NULL DEFAULT 0,
  `is_stolen`    tinyint(1)   NOT NULL DEFAULT 0,
  `is_insured`   tinyint(1)   NOT NULL DEFAULT 0,
  `created_at`   timestamp    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  `updated_at`   timestamp    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_plate` (`plate`),
  UNIQUE KEY `uk_vin` (`vin`),
  KEY `idx_owner` (`owner_type`, `owner_id`),
  KEY `idx_is_impounded` (`is_impounded`),
  KEY `idx_is_stolen` (`is_stolen`),
  KEY `idx_is_active` (`is_active`)
);

CREATE TABLE IF NOT EXISTS `vehicle_keys` (
  `id`                  int         NOT NULL AUTO_INCREMENT,
  `vehicle_uid`         int         NOT NULL,
  `char_id`             varchar(50) NOT NULL,
  `granted_by_char_id`  varchar(50) DEFAULT NULL,
  `is_active`           tinyint(1)  NOT NULL DEFAULT 1,
  `granted_at`          timestamp   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_vk` (`vehicle_uid`, `char_id`),
  KEY `idx_vk_char` (`char_id`),
  KEY `idx_vk_active` (`is_active`)
);

CREATE TABLE IF NOT EXISTS `vehicle_ownership_history` (
  `id`              int         NOT NULL AUTO_INCREMENT,
  `vehicle_uid`     int         NOT NULL,
  `from_owner_id`   varchar(50) DEFAULT NULL,
  `from_owner_type` varchar(30) DEFAULT NULL,
  `to_owner_id`     varchar(50) DEFAULT NULL,
  `to_owner_type`   varchar(30) DEFAULT NULL,
  `transfer_type`   varchar(30) NOT NULL DEFAULT 'transfer',
  `price`           int         NOT NULL DEFAULT 0,
  `actor_char_id`   varchar(50) DEFAULT NULL,
  `transferred_at`  timestamp   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_voh_uid` (`vehicle_uid`)
);

CREATE TABLE IF NOT EXISTS `vehicle_impounds` (
  `id`                    int          NOT NULL AUTO_INCREMENT,
  `vehicle_uid`           int          NOT NULL,
  `reason`                varchar(255) NOT NULL DEFAULT '',
  `impound_fee`           int          NOT NULL DEFAULT 0,
  `impounded_by_char_id`  varchar(50)  DEFAULT NULL,
  `lot_name`              varchar(80)  DEFAULT NULL,
  `released_at`           timestamp    NULL DEFAULT NULL,
  `released_by_char_id`   varchar(50)  DEFAULT NULL,
  `impounded_at`          timestamp    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_vi_uid` (`vehicle_uid`)
);

CREATE TABLE IF NOT EXISTS `vehicle_parking` (
  `vehicle_uid` int     NOT NULL,
  `x`           float   NOT NULL DEFAULT 0,
  `y`           float   NOT NULL DEFAULT 0,
  `z`           float   NOT NULL DEFAULT 0,
  `heading`     float   NOT NULL DEFAULT 0,
  `parked_at`   timestamp NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  PRIMARY KEY (`vehicle_uid`)
);

CREATE TABLE IF NOT EXISTS `vehicle_insurance` (
  `id`            int         NOT NULL AUTO_INCREMENT,
  `vehicle_uid`   int         NOT NULL,
  `policy_number` varchar(30) NOT NULL,
  `owner_char_id` varchar(50) DEFAULT NULL,
  `coverage_type` enum('basic','standard','premium') NOT NULL DEFAULT 'basic',
  `premium_paid`  int         NOT NULL DEFAULT 0,
  `is_active`     tinyint(1)  NOT NULL DEFAULT 1,
  `expires_at`    timestamp   NULL DEFAULT NULL,
  `created_at`    timestamp   NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  UNIQUE KEY `uk_policy` (`policy_number`),
  KEY `idx_ins_uid` (`vehicle_uid`),
  KEY `idx_ins_active` (`is_active`)
);

CREATE TABLE IF NOT EXISTS `vehicle_action_logs` (
  `id`           int          NOT NULL AUTO_INCREMENT,
  `vehicle_uid`  int          DEFAULT NULL,
  `actor_license` varchar(100) DEFAULT NULL,
  `actor_char_id` varchar(50) DEFAULT NULL,
  `actor_name`   varchar(100) DEFAULT NULL,
  `action`       varchar(80)  NOT NULL,
  `details`      longtext     DEFAULT NULL,
  `ip_address`   varchar(50)  DEFAULT NULL,
  `created_at`   timestamp    NOT NULL DEFAULT CURRENT_TIMESTAMP,
  PRIMARY KEY (`id`),
  KEY `idx_val_uid` (`vehicle_uid`),
  KEY `idx_val_action` (`action`),
  KEY `idx_val_created` (`created_at`)
);