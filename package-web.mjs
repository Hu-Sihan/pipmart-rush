import { readFileSync, writeFileSync, mkdirSync, readdirSync, statSync } from 'node:fs'
import { gzipSync } from 'node:zlib'
import { createHash } from 'node:crypto'
import { fileURLToPath } from 'node:url'

// The 11i GitHub importer accepts 12 MB. Keep the reusable engine outside web/.
process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const packed = gzipSync(readFileSync('web/index.wasm'), {level: 9})
const digest = createHash('sha256').update(packed).digest()
const filename = 'runtime/godot-' + digest.toString('hex').slice(0, 20) + '.bin'
mkdirSync('runtime', {recursive: true})
writeFileSync(filename, packed)

const js = readFileSync('web/index.js', 'utf8')
const start = 'return fetch(file).then(function (response) {'
const load = `async function loadEngine() {
			if (file !== 'index.wasm') return fetch(file)
			if (['localhost', '127.0.0.1', '[::1]'].includes(location.hostname)) {
				const local = await fetch(file)
				if (local.ok) return local
			}
			const mirrors = [
				'https://cdn.jsdelivr.net/gh/Hu-Sihan/pipmart-rush@main/${filename}',
				'https://raw.githubusercontent.com/Hu-Sihan/pipmart-rush/main/${filename}'
			]
			for (const url of mirrors) {
				try {
					const res = await fetch(url, {integrity: 'sha256-${digest.toString('base64')}', credentials: 'omit'})
					if (res.ok) return new Response(res.body.pipeThrough(new DecompressionStream('gzip')), {
						headers: {'Content-Type': 'application/wasm'}
					})
				} catch (_) {}
			}
			throw new Error('Could not download the Godot engine. Please reload.')
		}
		return loadEngine().then(function (response) {`
if (js.includes(start)) writeFileSync('web/index.js', js.replace(start, () => load))
else if (!js.includes(load)) throw Error('Export Web again before packaging the new engine.')
const size = readdirSync('web').filter(f => f !== 'index.wasm')
  .reduce((n, f) => n + statSync('web/' + f).size, 0)
if (size > 12_000_000) throw Error('11i sync exceeds 12 MB')
console.log('11i root', size, 'bytes. Engine', filename, packed.length, 'bytes.')
