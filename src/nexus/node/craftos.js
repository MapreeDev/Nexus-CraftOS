'use strict';
// craftos: the computer's APIs and the game events (craftos.on('redstone', ...))
const EventEmitter = require('events');
const craftos = new EventEmitter();
craftos.lastError = undefined;
craftos.once = function (name, f) {
  if (f) return EventEmitter.prototype.once.call(this, name, f);
  return new Promise(resolve => EventEmitter.prototype.once.call(this, name, (...args) => resolve(args)));
};

// players (players.lua, only with the nexus-relay running as a mod)
const players = new EventEmitter();
for (const name of ['list', 'using', 'near', 'ticket', 'redeem']) {
  players[name] = (a, b) => new Promise((resolve, reject) => {
    native.players(name, a, b, (why, value) => why ? reject(Object.assign(new Error(why), { code: 'ENOPLAYERS' })) : resolve(value));
  });
}
// the first listener loads players.lua, which is what makes the notices arrive
players.once('newListener', () => native.players());
craftos.players = players;

// .local names of the game network (names.lua)
const dns = (op, a, b) => new Promise((resolve, reject) => {
  native.dns(op, a, b, (code, value) => code ? reject(Object.assign(new Error(value), { code })) : resolve(value));
});
craftos.dns = {
  register: (name, port) => dns('register', String(name), Number(port)),
  unregister: async name => { await dns('unregister', String(name)); },
  lookup: name => dns('lookup', String(name)),
  list: () => dns('list'),
};

// programs of config.json that run in the background while Nexus is open
const services = (op, name, options) => new Promise((resolve, reject) => {
  native.services(op, name, options, (why, value) => why ? reject(new Error(why)) : resolve(value));
});
craftos.services = {
  list: () => services('list'),
  add: async (name, options) => { await services('add', String(name), options); },
};
for (const op of ['remove', 'start', 'stop', 'restart']) {
  craftos.services[op] = async name => { await services(op, String(name)); };
}

// one line for the player at this computer: on the Nexus bar (never on monitors) from a service, else in the terminal
craftos.notify = text => native.notify ? native.notify(String(text)) : console.log(String(text));

native.craftos(craftos);
module.exports = craftos;
