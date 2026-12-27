import hi, { answer } from './lib/esm.mjs'
import { readFileSync } from 'fs'
import dep, { label } from 'dep'
console.log(hi('static'), answer)
console.log(typeof readFileSync, dep(), label)
const later = await Promise.resolve('await no topo')
console.log(later)
