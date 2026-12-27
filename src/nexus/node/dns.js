'use strict';
// o dns do Node sobre o DNS da rede do jogo: so nome.local, pcN e localhost; o "endereco" e pcN
const ask = (op, name) => new Promise((resolve, reject) => {
  native.dns(op, name, null, (code, value) => code ? reject(new Error(value)) : resolve(value));
});

async function address(hostname, syscall) {
  const name = String(hostname).toLowerCase();
  if (/^pc\d+$/.test(name)) return name;
  if (name === 'localhost' || name === '127.0.0.1') return 'pc' + native.id();
  const found = name.endsWith('.local') && await ask('lookup', name).catch(() => null);
  if (found) return found.host;
  throw Object.assign(new Error(syscall + ' ENOTFOUND ' + hostname), { errno: -3008, code: 'ENOTFOUND', syscall, hostname });
}

const promises = {
  async lookup(hostname, options) {
    const found = { address: await address(hostname, 'getaddrinfo'), family: 4 };
    return options && options.all ? [found] : found;
  },
  async resolve4(hostname) { return [await address(hostname, 'queryA')]; },
};

// forma com callback: fora da Promise, para um erro do callback nao virar rejeicao
const back = (promise, ok, cb) => {
  if (typeof cb !== 'function') throw new TypeError('The "callback" argument must be of type function');
  promise.then(v => process.nextTick(ok, v), e => process.nextTick(cb, e));
};

module.exports = {
  lookup(hostname, options, cb) {
    if (typeof options === 'function') { cb = options; options = {}; }
    back(promises.lookup(hostname, options), r => Array.isArray(r) ? cb(null, r) : cb(null, r.address, r.family), cb);
  },
  resolve4(hostname, cb) { back(promises.resolve4(hostname), list => cb(null, list), cb); },
  promises,
};
