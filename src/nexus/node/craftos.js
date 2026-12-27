'use strict';
// craftos: as APIs do computador e os eventos do jogo (craftos.on('redstone', ...))
const EventEmitter = require('events');
const craftos = new EventEmitter();
craftos.lastError = undefined;
craftos.once = function (name, f) {
  if (f) return EventEmitter.prototype.once.call(this, name, f);
  return new Promise(resolve => EventEmitter.prototype.once.call(this, name, (...args) => resolve(args)));
};

// jogadores (players.lua, so com o nexus-relay rodando como mod)
const players = new EventEmitter();
for (const name of ['list', 'using', 'near', 'ticket', 'redeem']) {
  players[name] = (a, b) => new Promise((resolve, reject) => {
    native.players(name, a, b, (why, value) => why ? reject(Object.assign(new Error(why), { code: 'ENOPLAYERS' })) : resolve(value));
  });
}
// o primeiro ouvinte carrega o players.lua, que e quem faz os avisos chegarem
players.once('newListener', () => native.players());
craftos.players = players;

// nomes .local da rede do jogo (names.lua)
const dns = (op, a, b) => new Promise((resolve, reject) => {
  native.dns(op, a, b, (code, value) => code ? reject(Object.assign(new Error(value), { code })) : resolve(value));
});
craftos.dns = {
  register: (name, port) => dns('register', String(name), Number(port)),
  unregister: async name => { await dns('unregister', String(name)); },
  lookup: name => dns('lookup', String(name)),
  list: () => dns('list'),
};

native.craftos(craftos);
module.exports = craftos;
