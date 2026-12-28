const fs = require('node:fs');
const path = require('node:path');
const source = path.join(__dirname, '..', 'Resources');
const dest = path.join(__dirname, 'runtime-resources');
fs.rmSync(dest, {recursive: true, force: true});
fs.cpSync(source, dest, {recursive: true});
