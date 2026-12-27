import { label } from 'dep'
import path, { join } from 'node:path'
import cfg from './dir/index.js'
export const answer = 42
export default function hi(x) { return `hi ${x} ${label} ${join('a', 'b')} ${path.extname('f.txt')} ${cfg.length}` }
