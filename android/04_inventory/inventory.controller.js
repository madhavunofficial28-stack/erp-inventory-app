const db = require('../../config/db');

// 1. GET ALL PRODUCTS & WAREHOUSES
exports.getCatalogueAndWarehouses = async (req, res) => {
  try {
    const [warehouses] = await db.query('SELECT * FROM warehouses ORDER BY id');
    const [bins] = await db.query('SELECT * FROM warehouse_bins ORDER BY id');
    const [products] = await db.query(`
      SELECT p.*, w.name AS warehouse_name
      FROM inventory_products p
      LEFT JOIN warehouses w ON p.warehouse_id = w.id
      ORDER BY p.updated_at DESC
    `);

    const formattedWarehouses = warehouses.map((w) => ({
      ...w,
      bins: bins.filter((b) => b.warehouse_id === w.id),
    }));

    res.json({ success: true, warehouses: formattedWarehouses, products });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// 2. CREATE OR UPDATE SKU PRODUCT
exports.saveProduct = async (req, res) => {
  const {
    id, sku_code, product_name, category, uom,
    warehouse_id, bin_id, bin_code,
    purchase_price, selling_price, min_reorder_level, current_stock
  } = req.body;

  try {
    await db.query(
      `INSERT INTO inventory_products
        (id, sku_code, product_name, category, uom, warehouse_id, bin_id, bin_code, purchase_price, selling_price, min_reorder_level, current_stock)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON DUPLICATE KEY UPDATE
        sku_code = VALUES(sku_code),
        product_name = VALUES(product_name),
        category = VALUES(category),
        uom = VALUES(uom),
        warehouse_id = VALUES(warehouse_id),
        bin_id = VALUES(bin_id),
        bin_code = VALUES(bin_code),
        purchase_price = VALUES(purchase_price),
        selling_price = VALUES(selling_price),
        min_reorder_level = VALUES(min_reorder_level),
        current_stock = VALUES(current_stock)`,
      [
        id, sku_code, product_name, category, uom,
        warehouse_id, bin_id, bin_code,
        purchase_price, selling_price, min_reorder_level, current_stock
      ]
    );
    res.json({ success: true, message: 'SKU Product saved successfully' });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};

// 3. POST STOCK INWARD (GRN) - ATOMIC SQL TRANSACTION
exports.receiveStockGrn = async (req, res) => {
  const {
    product_id, warehouse_id, bin_code, qty_received,
    unit_cost, reference_doc_no, supplier_name, received_by, remarks
  } = req.body;

  const conn = await db.getConnection();
  try {
    await conn.beginTransaction();

    const [rows] = await conn.query(
      'SELECT current_stock FROM inventory_products WHERE id = ? FOR UPDATE',
      [product_id]
    );
    if (!rows.length) throw new Error('Product not found');

    const newBalance = Number(rows[0].current_stock) + Number(qty_received);
    await conn.query(
      `UPDATE inventory_products
       SET current_stock = ?, purchase_price = ?, warehouse_id = ?, bin_code = ?
       WHERE id = ?`,
      [newBalance, unit_cost, warehouse_id, bin_code, product_id]
    );

    const txnId = 'TXN-' + Date.now();
    await conn.query(
      `INSERT INTO stock_transactions
        (id, txn_code, product_id, warehouse_id, bin_code, txn_type, quantity_changed, running_balance, unit_cost, reference_doc_no, supplier_or_department, requested_by, remarks)
       VALUES (?, ?, ?, ?, ?, 'INWARD_GRN', ?, ?, ?, ?, ?, ?, ?)`,
      [
        txnId, txnId, product_id, warehouse_id, bin_code,
        qty_received, newBalance, unit_cost,
        reference_doc_no, supplier_name, received_by, remarks
      ]
    );

    await conn.commit();
    res.json({ success: true, running_balance: newBalance });
  } catch (err) {
    await conn.rollback();
    res.status(400).json({ success: false, message: err.message });
  } finally {
    conn.release();
  }
};

// 4. POST MATERIAL ISSUE (STOCK OUT) - ATOMIC SQL TRANSACTION WITH LOCK CHECK
exports.issueMaterialOutward = async (req, res) => {
  const {
    product_id, qty_to_issue, issue_slip_no,
    department, requested_by, remarks
  } = req.body;

  const conn = await db.getConnection();
  try {
    await conn.beginTransaction();

    const [rows] = await conn.query(
      'SELECT current_stock, warehouse_id, bin_code, purchase_price FROM inventory_products WHERE id = ? FOR UPDATE',
      [product_id]
    );
    if (!rows.length) throw new Error('SKU not found');

    const currentStock = Number(rows[0].current_stock);
    if (Number(qty_to_issue) > currentStock) {
      throw new Error(`Insufficient stock! Available: ${currentStock}`);
    }

    const newBalance = currentStock - Number(qty_to_issue);
    await conn.query(
      'UPDATE inventory_products SET current_stock = ? WHERE id = ?',
      [newBalance, product_id]
    );

    const txnId = 'TXN-' + Date.now();
    await conn.query(
      `INSERT INTO stock_transactions
        (id, txn_code, product_id, warehouse_id, bin_code, txn_type, quantity_changed, running_balance, unit_cost, reference_doc_no, supplier_or_department, requested_by, remarks)
       VALUES (?, ?, ?, ?, ?, 'MATERIAL_ISSUE', ?, ?, ?, ?, ?, ?, ?)`,
      [
        txnId, txnId, product_id, rows[0].warehouse_id, rows[0].bin_code,
        -Math.abs(qty_to_issue), newBalance, rows[0].purchase_price,
        issue_slip_no, department, requested_by, remarks
      ]
    );

    await conn.commit();
    res.json({ success: true, running_balance: newBalance });
  } catch (err) {
    await conn.rollback();
    res.status(400).json({ success: false, message: err.message });
  } finally {
    conn.release();
  }
};

// 5. GET CHRONOLOGICAL AUDIT LEDGER
exports.getStockLedger = async (req, res) => {
  try {
    const [ledger] = await db.query(`
      SELECT t.*, p.sku_code, p.product_name, p.uom, w.name AS warehouse_name
      FROM stock_transactions t
      JOIN inventory_products p ON t.product_id = p.id
      LEFT JOIN warehouses w ON t.warehouse_id = w.id
      ORDER BY t.created_at DESC
    `);
    res.json({ success: true, ledger });
  } catch (err) {
    res.status(500).json({ success: false, message: err.message });
  }
};