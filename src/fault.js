const fs = require('fs');
const path = require('path');

const FAULTS = ['none', 'crash', 'broken', 'slow'];
const SLOW_START_MS = 150000;

function readFault(file = path.join(__dirname, 'fault.json')) {
  try {
    const fault = JSON.parse(fs.readFileSync(file, 'utf8')).fault;
    return FAULTS.includes(fault) ? fault : 'none';
  } catch {
    return 'none';
  }
}

function brokenOrders(fault) {
  return (req, res, next) => {
    if (fault === 'broken') {
      return res.status(500).json({ message: 'injected fault: broken' });
    }
    next();
  };
}

function startDelay(fault) {
  return fault === 'slow' ? SLOW_START_MS : 0;
}

module.exports = { FAULTS, SLOW_START_MS, readFault, brokenOrders, startDelay };
