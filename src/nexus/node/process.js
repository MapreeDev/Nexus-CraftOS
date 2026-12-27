'use strict';
const EventEmitter = require('events');
const process = new EventEmitter();
const start = Date.now();
const stream = color => ({
  isTTY: true,
  write(s, enc, cb) {
    native.write(s, color);
    const f = cb || enc;
    if (typeof f === 'function') process.nextTick(f);
    return true;
  },
  on() { return this; },
  once() { return this; },
});
const stdin = new EventEmitter();
stdin.setEncoding = function () { return this; };
stdin.on = stdin.addListener = function (name, f) {
  EventEmitter.prototype.on.call(this, name, f);
  if (name === 'data') native.stdin(line => this.emit('data', line));
  return this;
};
Object.assign(process, {
  argv: native.argv,
  execArgv: [],
  env: native.env,
  platform: 'craftos',
  arch: 'lua',
  pid: native.id(),
  version: 'v22.0.0',
  versions: { node: '22.0.0' },
  exitCode: undefined,
  cwd: () => native.cwd(),
  uptime: () => (Date.now() - start) / 1000,
  nextTick: (f, ...a) => native.nextTick(f, ...a),
  exit: c => native.exit(c === undefined ? process.exitCode : c),
  hrtime: prev => {
    const ms = Date.now(), s = Math.floor(ms / 1000), ns = (ms % 1000) * 1e6;
    if (!prev) return [s, ns];
    const ds = s - prev[0], dn = ns - prev[1];
    return dn < 0 ? [ds - 1, dn + 1e9] : [ds, dn];
  },
  memoryUsage: () => ({ rss: 0, heapTotal: 0, heapUsed: 0 }),
  stdout: stream(),
  stderr: stream('red'),
  stdin,
});
native.hooks(
  err => {
    if (!process.listenerCount('uncaughtException')) return false;
    process.emit('uncaughtException', err);
    return true;
  },
  code => { process.emit('exit', process.exitCode === undefined ? code : process.exitCode); },
);
module.exports = process;
