const express = require('express');
const router = express.Router();
const inventoryController = require('./inventory.controller');

router.get('/catalogue', inventoryController.getCatalogueAndWarehouses);
router.post('/products', inventoryController.saveProduct);
router.get('/ledger', inventoryController.getStockLedger);
router.post('/grn-inward', inventoryController.receiveStockGrn);
router.post('/material-issue', inventoryController.issueMaterialOutward);

module.exports = router;