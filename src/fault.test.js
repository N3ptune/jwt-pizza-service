const fs = require('fs');
const os = require('os');
const path = require('path');
const { FAULTS, SLOW_START_MS, readFault, brokenOrders, startDelay } = require('./fault.js');

function tempFile(contents) {
  const file = path.join(fs.mkdtempSync(path.join(os.tmpdir(), 'fault-')), 'fault.json');
  fs.writeFileSync(file, contents);
  return file;
}

describe('readFault', () => {
  test('defaults to none when the file is missing', () => {
    expect(readFault(path.join(os.tmpdir(), 'does-not-exist', 'fault.json'))).toBe('none');
  });

  test('defaults to none on invalid JSON', () => {
    expect(readFault(tempFile('not json'))).toBe('none');
  });

  test('defaults to none on an unknown fault', () => {
    expect(readFault(tempFile('{"fault": "explode"}'))).toBe('none');
  });

  test.each(FAULTS)('reads %s', (fault) => {
    expect(readFault(tempFile(JSON.stringify({ fault })))).toBe(fault);
  });

  test('the default file path does not throw', () => {
    expect(FAULTS).toContain(readFault());
  });
});

describe('brokenOrders', () => {
  function run(fault) {
    const res = { status: jest.fn().mockReturnThis(), json: jest.fn().mockReturnThis() };
    const next = jest.fn();
    brokenOrders(fault)({}, res, next);
    return { res, next };
  }

  test('returns 500 when broken', () => {
    const { res, next } = run('broken');
    expect(res.status).toHaveBeenCalledWith(500);
    expect(next).not.toHaveBeenCalled();
  });

  test('passes through otherwise', () => {
    const { res, next } = run('none');
    expect(res.status).not.toHaveBeenCalled();
    expect(next).toHaveBeenCalled();
  });
});

describe('startDelay', () => {
  test('delays only when slow', () => {
    expect(startDelay('slow')).toBe(SLOW_START_MS);
    expect(startDelay('none')).toBe(0);
    expect(startDelay('crash')).toBe(0);
  });
});
