exports.name = 'a'
const b = require('./b')
exports.fromB = b.sawA
exports.done = true
