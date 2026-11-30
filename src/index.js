const app = require('./service.js');
const metrics = require('./metrics.js');
const logger = require('./logger.js');
const fault = require('./fault.js');

const activeFault = fault.readFault();
if (activeFault === 'crash') {
  console.error('injected fault: crash');
  process.exit(1);
}

metrics.sendMetricsPeriodically(10000);
logger.start();

const port = process.argv[2] || 3000;
setTimeout(() => {
  app.listen(port, () => {
    console.log(`Server started on port ${port} (fault: ${activeFault})`);
  });
}, fault.startDelay(activeFault));
