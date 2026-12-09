-- ============================================================================
-- ERP INVENTORY & STOCK CONTROL MODULE - SQL SCHEMA & SEED DATA
-- Compatible with MySQL / MariaDB (Aiven Cloud SQL)
-- ============================================================================

CREATE TABLE IF NOT EXISTS warehouses (
  id VARCHAR(32) PRIMARY KEY,
  warehouse_code VARCHAR(32) NOT NULL UNIQUE,
  name VARCHAR(120) NOT NULL,
  type VARCHAR(100) DEFAULT 'General Store',
  manager_name VARCHAR(100),
  max_capacity INT DEFAULT 2500,
  status VARCHAR(20) DEFAULT 'Active',
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS warehouse_bins (
  id VARCHAR(32) PRIMARY KEY,
  warehouse_id VARCHAR(32) NOT NULL,
  zone_code VARCHAR(16) NOT NULL,
  rack_code VARCHAR(16) NOT NULL,
  bin_code VARCHAR(16) NOT NULL,
  capacity_units INT DEFAULT 500,
  FOREIGN KEY (warehouse_id) REFERENCES warehouses(id) ON DELETE CASCADE
);

CREATE TABLE IF NOT EXISTS inventory_products (
  id VARCHAR(32) PRIMARY KEY,
  sku_code VARCHAR(50) NOT NULL UNIQUE,
  product_name VARCHAR(180) NOT NULL,
  category VARCHAR(60) NOT NULL,
  uom VARCHAR(20) NOT NULL DEFAULT 'Pcs',
  warehouse_id VARCHAR(32) NOT NULL,
  bin_id VARCHAR(32) NOT NULL,
  bin_code VARCHAR(40) NOT NULL,
  purchase_price DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
  selling_price DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
  min_reorder_level INT NOT NULL DEFAULT 10,
  current_stock INT NOT NULL DEFAULT 0,
  updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
  FOREIGN KEY (warehouse_id) REFERENCES warehouses(id)
);

CREATE TABLE IF NOT EXISTS stock_transactions (
  id VARCHAR(40) PRIMARY KEY,
  txn_code VARCHAR(40) NOT NULL UNIQUE,
  product_id VARCHAR(32) NOT NULL,
  warehouse_id VARCHAR(32) NOT NULL,
  bin_code VARCHAR(40) NOT NULL,
  txn_type ENUM('INWARD_GRN', 'MATERIAL_ISSUE', 'ADJUSTMENT', 'TRANSFER') NOT NULL,
  quantity_changed INT NOT NULL,
  running_balance INT NOT NULL,
  unit_cost DECIMAL(12, 2) DEFAULT 0.00,
  reference_doc_no VARCHAR(60),
  supplier_or_department VARCHAR(140),
  requested_by VARCHAR(100),
  remarks TEXT,
  created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
  FOREIGN KEY (product_id) REFERENCES inventory_products(id)
);

-- Seed Initial Warehouses
INSERT IGNORE INTO warehouses (id, warehouse_code, name, type, manager_name, max_capacity) VALUES
('WH-01', 'MPS-A1', 'Main Plant Store', 'Automation Spares & Packaging', 'Rajesh Sharma', 2500),
('WH-02', 'RMG-B2', 'Raw Material Godown', 'Metals, Coils & Polymers', 'Vikram Patel', 5000),
('WH-03', 'FGH-C1', 'Finished Goods Hub', 'QC Approved Dispatch Bay', 'Ankit Desai', 1800),
('WH-04', 'CCS-D4', 'Chemical & Lube Vault', 'Temp-Controlled Hazmat Bay', 'Dr. Neha Kulkarni', 1200);

-- Seed Initial Warehouse Bins
INSERT IGNORE INTO warehouse_bins (id, warehouse_id, zone_code, rack_code, bin_code, capacity_units) VALUES
('BIN-101', 'WH-01', 'Z1', 'R01', 'B01', 600),
('BIN-102', 'WH-01', 'Z1', 'R01', 'B02', 600),
('BIN-103', 'WH-01', 'Z1', 'R02', 'B04', 650),
('BIN-201', 'WH-02', 'Z1', 'R01', 'B01', 1500),
('BIN-301', 'WH-03', 'FG', 'R01', 'B01', 600),
('BIN-401', 'WH-04', 'CC', 'R01', 'B01', 600);