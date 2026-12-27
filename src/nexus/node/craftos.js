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

native.craftos(craftos);
module.exports = craftos;
