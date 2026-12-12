// sfdx-lwc-jest rejects unknown flags such as --passWithNoTests unless they follow "--".
// This wrapper always passes --passWithNoTests to Jest so "npm run test:unit" works with and
// without LWC tests, and it forwards any other arguments.
const { spawnSync } = require('node:child_process');
const path = require('node:path');

const bin = require.resolve('@salesforce/sfdx-lwc-jest/bin/sfdx-lwc-jest');
const extra = process.argv.slice(2).filter((a) => a !== '--passWithNoTests');
const result = spawnSync(process.execPath, [bin, ...extra, '--', '--passWithNoTests'], {
    stdio: 'inherit',
    cwd: path.resolve(__dirname, '..')
});
process.exit(result.status ?? 1);
