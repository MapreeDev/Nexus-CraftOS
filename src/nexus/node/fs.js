'use strict';
const { Buffer } = require('buffer');
const path = require('path');
const encodingOf = o => typeof o === 'string' ? o : o && o.encoding || undefined;
const view = u => new Buffer(u.buffer, u.byteOffset, u.length);

class Stats {
  constructor(s) {
    this.size = s.size;
    this.mtimeMs = s.mtime;
    this.mtime = new Date(s.mtime);
    this._dir = s.dir;
  }
  isFile() { return !this._dir; }
  isDirectory() { return this._dir; }
  isSymbolicLink() { return false; }
}
class Dirent extends Stats {
  constructor(dir, name) {
    super(native.stat(path.join(dir, name)));
    this.name = name;
    this.parentPath = this.path = dir;
  }
}
const sync = {
  readFile(p, o) {
    const enc = encodingOf(o);
    const r = native.read(p, enc);
    return enc ? r : view(r);
  },
  writeFile(p, data, o) { native.writeFile(p, data, encodingOf(o), o && o.flag === 'a'); },
  appendFile(p, data, o) { native.writeFile(p, data, encodingOf(o), true); },
  stat: p => new Stats(native.stat(p)),
  readdir(p, o) {
    const names = native.readdir(p);
    return o && o.withFileTypes ? names.map(n => new Dirent(String(p), n)) : names;
  },
  access(p) { native.stat(p); },
  mkdir(p, o) { native.mkdir(p, o && o.recursive); },
  rm(p, o) { native.remove(p, 'rm', o && o.recursive, o && o.force); },
  rmdir(p, o) { native.remove(p, 'rmdir', o && o.recursive); },
  unlink(p) { native.remove(p, 'unlink'); },
  rename(a, b) { native.rename(a, b); },
  copyFile(a, b) { native.rename(a, b, true); },
};
sync.lstat = sync.stat;

const fs = { Stats, Dirent, promises: {}, existsSync: p => native.exists(p) };
for (const name of Object.keys(sync)) {
  const run = sync[name];
  fs[name + 'Sync'] = run;
  // a resposta chega depois, como E/S de verdade
  fs[name] = (...args) => {
    const cb = args.pop();
    if (typeof cb !== 'function') throw new TypeError('The "cb" argument must be of type function');
    setImmediate(() => {
      let result;
      try { result = run(...args); } catch (e) { return cb(e); }
      cb(null, result);
    });
  };
  fs.promises[name] = (...args) => new Promise((resolve, reject) => {
    setImmediate(() => {
      try { resolve(run(...args)); } catch (e) { reject(e); }
    });
  });
}
module.exports = fs;
